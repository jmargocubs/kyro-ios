#if os(iOS)
import Foundation
import Nuke

/// Replaces oversized square covers in the disk cache with the copy `CoverArtworkReducer` makes.
///
/// The picture being decoded now is unaffected: it uses the bytes it already has. The smaller copy is
/// written afterwards, so the next decode of the same cover, at any size, reads that instead. This
/// also catches covers an earlier build left in the cache.
final class CoverArtworkPipelineDelegate: ImagePipeline.Delegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.cubbiestream.kyro.cover-artwork", qos: .utility)
    private let history = CoverArtworkReductionHistory()

    func imageDecoder(for context: ImageDecodingContext, pipeline: ImagePipeline) -> (any ImageDecoding)? {
        if context.isCompleted, context.data.count >= CoverArtworkReducer.minimumBytes {
            reduceLater(context.data, for: context.request, pipeline: pipeline)
        }
        return pipeline.configuration.makeImageDecoder(context)
    }

    private func reduceLater(_ data: Data, for request: ImageRequest, pipeline: ImagePipeline) {
        guard let scheme = request.url?.scheme?.lowercased(), scheme == "https" || scheme == "http",
              !request.options.contains(.disableDiskCacheWrites),
              let imageID = request.imageID, history.claim(imageID) else { return }
        // The disk cache keeps one copy per picture, stored without decode options.
        var original = request
        original.thumbnail = nil
        original.processors = []
        queue.async { [self] in
            defer { history.finish(imageID) }
            autoreleasepool {
                if let reduced = CoverArtworkReducer.reduced(data) {
                    pipeline.cache.storeCachedData(reduced, for: original)
                }
            }
        }
    }
}
#endif
