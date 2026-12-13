import Foundation
import Photos
import CryptoKit
#if os(macOS)
import AppKit
#endif

/// Detects exact and visually similar duplicate photos inside Apple's Photos app
/// using the public PhotoKit framework. Deleted items are moved safely to Photos'
/// Recently Deleted album (recoverable for 30 days).
enum PhotosDuplicateEngine {

    static func authorizationState() -> PhotoLibraryAuthState {
        mapStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    static func requestAuthorization() async -> PhotoLibraryAuthState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return mapStatus(status)
    }

    private static func mapStatus(_ status: PHAuthorizationStatus) -> PhotoLibraryAuthState {
        switch status {
        case .authorized:
            return .authorized
        case .limited:
            return .limited
        case .denied, .restricted:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    /// Scans the user's Photos library for exact and visually similar duplicate images.
    static func scanDuplicatePhotos(
        maxAssets: Int = 4_000,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async -> [PhotoDuplicateGroup] {
        #if os(macOS)
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        fetchOptions.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        let assets = PHAsset.fetchAssets(with: fetchOptions)

        let total = min(assets.count, maxAssets)
        guard total > 1 else {
            onProgress(1.0, "No duplicates found")
            return []
        }

        onProgress(0.05, "Analyzing \(total) photos from Photos Library…")

        struct IndexedAsset {
            let localIdentifier: String
            let filename: String
            let pixelWidth: Int
            let pixelHeight: Int
            let creationDate: Date?
            let isFavorite: Bool
            let dHash: UInt64
        }

        let manager = PHImageManager.default()
        let requestOpts = PHImageRequestOptions()
        requestOpts.isSynchronous = true
        requestOpts.deliveryMode = .fastFormat
        requestOpts.resizeMode = .fast
        requestOpts.isNetworkAccessAllowed = false

        let targetSize = CGSize(width: 64, height: 64)
        var indexed: [IndexedAsset] = []
        indexed.reserveCapacity(total)

        for i in 0..<total {
            if Task.isCancelled { break }
            let asset = assets.object(at: i)
            let localID = asset.localIdentifier
            let pixelW = asset.pixelWidth
            let pixelH = asset.pixelHeight
            let creationDate = asset.creationDate
            let isFavorite = asset.isFavorite

            var computedHash: UInt64?
            manager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: requestOpts
            ) { image, _ in
                if let image {
                    computedHash = differenceHash(of: image)
                }
            }

            if let dHash = computedHash {
                let resources = PHAssetResource.assetResources(for: asset)
                let filename = resources.first?.originalFilename ?? "Photo"
                indexed.append(
                    IndexedAsset(
                        localIdentifier: localID,
                        filename: filename,
                        pixelWidth: pixelW,
                        pixelHeight: pixelH,
                        creationDate: creationDate,
                        isFavorite: isFavorite,
                        dHash: dHash
                    )
                )
            }

            if i % 40 == 0 || i == total - 1 {
                let frac = 0.05 + 0.65 * (Double(i + 1) / Double(total))
                onProgress(frac, "Fingerprinting photos (\(i + 1) of \(total))…")
            }
        }

        onProgress(0.75, "Grouping exact & similar matches…")

        // Cluster photos with Hamming distance <= 5 (exact = identical dimensions + dHash distance == 0)
        var visited = Set<Int>()
        var rawGroups: [(isExact: Bool, members: [IndexedAsset])] = []

        for i in 0..<indexed.count {
            if visited.contains(i) { continue }
            var cluster: [IndexedAsset] = [indexed[i]]
            visited.insert(i)

            for j in (i + 1)..<indexed.count {
                if visited.contains(j) { continue }
                let dist = (indexed[i].dHash ^ indexed[j].dHash).nonzeroBitCount
                if dist <= 5 {
                    cluster.append(indexed[j])
                    visited.insert(j)
                }
            }

            if cluster.count >= 2 {
                let allSameDims = cluster.allSatisfy {
                    $0.pixelWidth == cluster[0].pixelWidth && $0.pixelHeight == cluster[0].pixelHeight
                }
                let allZeroDist = cluster.allSatisfy {
                    ($0.dHash ^ cluster[0].dHash).nonzeroBitCount == 0
                }
                rawGroups.append((isExact: allSameDims && allZeroDist, members: cluster))
            }
        }

        onProgress(0.88, "Estimating sizes & selecting originals…")

        // Fetch byte sizes only for matched duplicate candidates to stay fast and public-API clean
        var groups: [PhotoDuplicateGroup] = []
        let sizeOpts = PHImageRequestOptions()
        sizeOpts.isSynchronous = true
        sizeOpts.isNetworkAccessAllowed = false
        sizeOpts.version = .current

        let idToAsset: [String: PHAsset] = {
            let ids = rawGroups.flatMap { $0.members.map(\.localIdentifier) }
            guard !ids.isEmpty else { return [:] }
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            var map: [String: PHAsset] = [:]
            fetched.enumerateObjects { asset, _, _ in
                map[asset.localIdentifier] = asset
            }
            return map
        }()

        for (isExact, members) in rawGroups {
            var items: [PhotoDuplicateItem] = []
            for member in members {
                var byteSize: Int64 = 0
                if let asset = idToAsset[member.localIdentifier] {
                    manager.requestImageDataAndOrientation(for: asset, options: sizeOpts) { data, _, _, _ in
                        if let data {
                            byteSize = Int64(data.count)
                        }
                    }
                }
                items.append(
                    PhotoDuplicateItem(
                        id: member.localIdentifier,
                        filename: member.filename,
                        pixelWidth: member.pixelWidth,
                        pixelHeight: member.pixelHeight,
                        fileSizeBytes: byteSize,
                        creationDate: member.creationDate,
                        isFavorite: member.isFavorite,
                        isBestKeep: false,
                        isSelected: false
                    )
                )
            }

            // Pick the best original to keep: Favorite > Highest Resolution > Largest Size > Oldest Date
            items.sort { a, b in
                if a.isFavorite != b.isFavorite { return a.isFavorite }
                let areaA = a.pixelWidth * a.pixelHeight
                let areaB = b.pixelWidth * b.pixelHeight
                if areaA != areaB { return areaA > areaB }
                if a.fileSizeBytes != b.fileSizeBytes { return a.fileSizeBytes > b.fileSizeBytes }
                return (a.creationDate ?? .distantFuture) < (b.creationDate ?? .distantFuture)
            }

            for idx in items.indices {
                items[idx].isBestKeep = (idx == 0)
                items[idx].isSelected = (idx > 0)
            }

            // Refine exact flag if we also have byte sizes for all items
            let verifiedExact: Bool
            if isExact && items.allSatisfy({ $0.fileSizeBytes > 0 }) {
                verifiedExact = items.allSatisfy { $0.fileSizeBytes == items[0].fileSizeBytes }
            } else {
                verifiedExact = isExact
            }

            groups.append(
                PhotoDuplicateGroup(
                    id: items.map(\.id).sorted().joined(separator: "|"),
                    isExactMatch: verifiedExact,
                    items: items
                )
            )
        }

        groups.sort { a, b in
            if a.isExactMatch != b.isExactMatch { return a.isExactMatch }
            return a.reclaimableBytes > b.reclaimableBytes
        }

        onProgress(1.0, "Found \(groups.count) duplicate \(groups.count == 1 ? "group" : "groups")")
        return groups
        #else
        return []
        #endif
    }

    #if os(macOS)
    /// Computes a 64-bit difference hash (dHash) on a 9×8 grayscale grid.
    private static func differenceHash(of image: NSImage) -> UInt64? {
        var rect = CGRect(x: 0, y: 0, width: 9, height: 8)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        var pixels = [UInt8](repeating: 0, count: 72)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: 9,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 9,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: 9, height: 8))

        var hash: UInt64 = 0
        var bit = 0
        for row in 0..<8 {
            for col in 0..<8 {
                let left = pixels[row * 9 + col]
                let right = pixels[row * 9 + col + 1]
                if left > right {
                    hash |= (1 << bit)
                }
                bit += 1
            }
        }
        return hash
    }

    nonisolated private static let thumbnailManager = PHCachingImageManager()

    /// Thread-safe box to cancel an in-flight PhotoKit request and resume a continuation at most once.
    nonisolated private final class ThumbnailRequestToken: @unchecked Sendable {
        private let lock = NSLock()
        private var requestID: PHImageRequestID = PHInvalidImageRequestID
        private var resumed = false

        func setRequestID(_ id: PHImageRequestID) {
            lock.lock()
            requestID = id
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            let id = requestID
            requestID = PHInvalidImageRequestID
            lock.unlock()
            if id != PHInvalidImageRequestID {
                PhotosDuplicateEngine.thumbnailManager.cancelImageRequest(id)
            }
        }

        func tryResume(_ continuation: CheckedContinuation<NSImage?, Never>, with image: NSImage?) {
            lock.lock()
            let shouldResume = !resumed
            resumed = true
            requestID = PHInvalidImageRequestID
            lock.unlock()
            if shouldResume {
                continuation.resume(returning: image)
            }
        }
    }

    /// Loads a display thumbnail for a PhotoKit asset asynchronously and cancels cleanly on scroll-away.
    static func fetchThumbnail(localIdentifier: String, size: CGSize) async -> NSImage? {
        let token = ThumbnailRequestToken()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    token.tryResume(continuation, with: nil)
                    return
                }
                let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
                guard let asset = fetched.firstObject else {
                    token.tryResume(continuation, with: nil)
                    return
                }
                let opts = PHImageRequestOptions()
                opts.deliveryMode = .highQualityFormat
                opts.resizeMode = .fast
                opts.isNetworkAccessAllowed = true
                let reqID = thumbnailManager.requestImage(
                    for: asset,
                    targetSize: size,
                    contentMode: .aspectFill,
                    options: opts
                ) { image, _ in
                    token.tryResume(continuation, with: image)
                }
                token.setRequestID(reqID)
            }
        } onCancel: {
            token.cancel()
        }
    }
    #endif

    /// Safely moves selected photos to Apple Photos' Recently Deleted album (30-day recovery).
    static func deletePhotos(localIdentifiers: [String]) async -> Result<Int, Error> {
        guard !localIdentifiers.isEmpty else { return .success(0) }
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        guard fetched.count > 0 else { return .success(0) }
        let count = fetched.count
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(fetched)
            }
            return .success(count)
        } catch {
            return .failure(error)
        }
    }
}
