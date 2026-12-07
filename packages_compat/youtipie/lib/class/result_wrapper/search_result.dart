import '../chunks/history_chunk.dart';
import 'list_wrapper_base.dart';

class YoutiPieSearchResult extends YoutiPieListWrapper<YoutiPieHistoryChunk> {
  const YoutiPieSearchResult({super.items = const [], super.cacheKey, super.continuation, super.paging, super.nextPage, this.correctedQuery = const []});

  final List<({String text, bool corrected})> correctedQuery;
}
