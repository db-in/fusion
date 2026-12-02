# Image Pipeline

Fusion loads remote images through one internal pipeline. Each request checks a memory cache of decoded bitmaps first, then joins a download already in flight for the same URL and size, then reads the disk cache, and only then downloads. Concurrent requests for the same key share one download and one decode. Decoding can downsample the image with ImageIO so that a thumbnail never holds the full-size bitmap. The pipeline is internal, so app code reaches it through `load(on:at:)`, `UIImage.loadOrDownload`, `UIImage.flushCache`, and `AsyncImageCached`.

```text
image request (url, maxPixelSize)
        |
        +-- 1. memory (NSCache) ------- hit ----> badge ----> UIImage
        |        miss (skipped when reload)
        +-- 2. inFlight[key] --------- found ---> await shared Task
        |        not found
        +-- 3. detached Task: load()
        |        +-- URLCache.appGroup --- hit ---> decode
        |        +-- storage or file URL - hit ---> decode
        |        +-- download() -> URLSession ---> decode
        |             (writes URLCache and storage)
        +-- 4. memory.setObject(image, cost) ---> badge ----> UIImage

caller A --+
caller B --+--> inFlight["url#128"] --> one Task --> one download, one decode
caller C --+
```

## Lookup chain

1. **Memory.** `NSCache<NSString, UIImage>` keyed by the URL, or by `url#N` when a valid size is given. A full-size entry also serves a sized request. The synchronous lookup is `cached(url:maxPixelSize:allowsBadge:)`, and it does no I/O.
2. **In flight.** Requests with the same key join the same `Task`. Reload requests use a separate `reload|` key, so they never join a normal load.
3. **Disk.** `URLCache.appGroup` holds the encoded response. The optional `storage` directory is checked next, then a local file URL.
4. **Network.** `URLSession.shared` downloads the bytes. Only a non-empty response with an HTTP status in `200..<300` is stored, in `URLCache.appGroup` and in `storage`.
5. **Decode.** GIF URLs are decoded frame by frame at full size. Other data is thumbnailed with ImageIO when a size is set, and otherwise decoded at full size and prepared for display, except on watchOS.
6. **Store.** The decoded image goes into the memory cache with its memory cost. The badge, if one applies, is composed on each resolve and is not cached.

## Coalescing

The first caller creates the task on the pipeline actor and stores it in `inFlight`. Later callers with the same key await that task. The entry is removed by the first caller that resumes after the task finishes. Cancelling the awaiting caller does not cancel the download, and the result still fills the memory and disk caches. A shared download uses the `storage` value of the first caller only.

## Downsampling

`maxPixelSize` sets the longest side of the decoded bitmap in pixels. The thumbnail is never larger than the source, so images are not upscaled. When a size is given, ImageIO creates the thumbnail directly from the encoded data. Only if thumbnailing fails does the pipeline fall back to a full-size decode.

When `maxPixelSize` is `nil`, `AsyncImageCached` uses the screen's native longest side, not a small size. Pass a size for list thumbnails.

## Memory budget

The memory cache holds up to `128 * 1024 * 1024` bytes (128 MiB). Each entry costs `bytesPerRow * height` of its `CGImage`, so a 1024 × 1024 RGBA image costs about 4 MiB, and about 32 such images fit before eviction. `NSCache` evicts entries on its own when the total cost passes the limit. Change the limit with `UIImage.memoryCacheLimit`.

## Example

```swift
import UIKit
import Fusion

final class AvatarCell: UITableViewCell {
    let avatar = UIImageView()

    func configure(url: String) {
        avatar.image = nil
        url.load(on: avatar, at: \.image, allowsBadge: false)
    }
}
```

In SwiftUI, pass a size for thumbnails, and a placeholder for the loading state:

```swift
import SwiftUI
import Fusion

struct AvatarView: View {
    let url: String

    var body: some View {
        AsyncImageCached(url,
                         maxPixelSize: 128,
                         content: { image in
                             image.resizable().scaledToFit()
                         },
                         placeholder: {
                             ProgressView()
                         })
    }
}
```

Clear the memory cache and the URL cache, for example on logout:

```swift
UIImage.flushCache()
```

## Complexity and cost

Baseline numbers below are on iOS, from `Benchmarks/Baselines/2.1.1-M4Pro.md` (Time/op).

- Memory hit (`testMemoryCacheHit`): O(1) average, 104 ns. Memory miss (`testMemoryCacheMiss`): 142 ns.
- Joining an in-flight task: O(1) average, plus the actor hop.
- `URLCache.appGroup` access (`testURLCacheAppGroupAccess`): 1,148 ns.
- Read and decode from the URL cache (`testURLCacheLoadAndDecode`): 323,993 ns, with a relative standard deviation of 58.347%, so treat it as a rough figure.
- Decode of a 1024 × 1024 PNG at full size (`testDecodeFullSize1024`): 1,422,260 ns, with 121,621 kB peak memory.
- Decode of the same PNG downsampled to 128 pixels (`testDecodeDownsampled1024To128`): 2,794,540 ns, with 40,396 kB peak memory. The thumbnail is slower to decode but uses about a third of the peak memory.
- Flush of a cache with 20 images (`testFlushCacheWith20Images`): 22,800 ns.
- Decoding is O(n), where n is the number of source pixels. A memory hit does not decode.

## Common mistakes

- Calling `ImagePipeline` from app code. It is internal, so use `load(on:at:)`, `UIImage.loadOrDownload`, or `AsyncImageCached`.
- Leaving `maxPixelSize` out for thumbnails. The full-size decode of a 1024 × 1024 PNG takes about 1.4 ms and 122 MB peak in the baseline.
- Expecting `.gif` URLs to be downsampled. GIF data is decoded at full size, and `maxPixelSize` is ignored.
- Expecting `UIImage.flushCache()` to cancel downloads in flight. They finish and fill the memory cache again.
- Calling `UIImage.flushCache(storage:)` on the main thread with a large storage directory. It performs synchronous file removal.
- Expecting `load(on:at:)` to always assign asynchronously. A memory hit assigns the image immediately on the calling thread.
- Expecting badges to be cached. The badge is composed on every resolve, and the composed image is not stored.
- Passing a different `storage` to a concurrent caller and expecting it to be used. The first caller's storage is used for a shared download.

## See also

- <doc:PerformanceBudgets>
- <doc:StorageArchitecture>
- ``AsyncImageCached``
- ``ImageConvertible``
- `UIImage.loadOrDownload(url:allowsBadge:storage:then:)`
- `UIImage.loadCache(url:allowsBadge:storage:)`
- `UIImage.flushCache(storage:)`
- `UIImage.memoryCacheLimit`
- ``ImageConvertible/load(on:at:allowsBadge:storage:)``
