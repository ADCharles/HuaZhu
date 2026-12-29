import 'package:flutter/painting.dart';

import '../../widgets/ecjtu_image_cache.dart';

class LocalCacheManager {
  Future<int> clearCache() async {
    final images = PaintingBinding.instance.imageCache;
    final count = images.currentSize + images.pendingImageCount;
    images.clear();
    EcjtuImageCache.clear();
    return count;
  }
}
