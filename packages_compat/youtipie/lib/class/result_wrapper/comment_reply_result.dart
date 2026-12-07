import '../comments/comment_info_item_base.dart';
import 'list_wrapper_base.dart';

class YoutiPieCommentReplyResult extends YoutiPieListWrapper<CommentInfoItemBase> {
  const YoutiPieCommentReplyResult({required this.commentId, required super.items, super.cacheKey, super.continuation, super.paging, super.nextPage});

  final String commentId;

  /// Appends replies the target does not already hold.
  void transferLocalItemsTo(YoutiPieCommentReplyResult result) {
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
