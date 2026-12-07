import '../../core/enum.dart';
import '../comments/comment_info_item.dart';
import 'list_wrapper_base.dart';

class YoutiPieCommentResult extends YoutiPieListWrapper<CommentInfoItem> {
  const YoutiPieCommentResult({
    super.items = const [],
    super.cacheKey,
    super.continuation, super.paging, super.nextPage,
    this.videoId,
    this.commentsCount,
    this.pausedMessage,
    this.createParams,
    this.sorters = const {},
  });

  final String? videoId, pausedMessage;
  final int? commentsCount;
  final String? createParams;
  final Map<CommentsSortType, String> sorters;

  CommentInfoItem? operator [](int index) => index >= 0 && index < items.length ? items[index] : null;

  /// Appends items the target does not already hold, newest first preserved.
  void transferLocalItemsTo(YoutiPieCommentResult result) {
    final existing = result.items.map((item) => item.commentId).toSet();
    try {
      for (final item in items) {
        if (existing.add(item.commentId)) result.items.add(item);
      }
    } catch (_) {
      // target holds an unmodifiable list
    }
  }
}
