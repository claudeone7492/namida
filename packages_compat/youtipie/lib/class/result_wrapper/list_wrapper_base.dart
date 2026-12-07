import '../execute_details.dart';
import '../items_sort.dart';
import '../map_serializable.dart';

/// Mutable cursor for a list that paginates in place.
class PagingState {
  PagingState(this.continuation);

  String? continuation;
}

class YoutiPieListWrapper<T extends MapSerializable> extends MapSerializable {
  const YoutiPieListWrapper({
    required this.items,
    this.cacheKey,
    String? continuation,
    this.paging,
    this.nextPage,
  }) : _continuation = continuation;

  final List<T> items;
  @override
  final String? cacheKey;
  final String? _continuation;

  /// Mutable continuation holder; present when the list can paginate.
  final PagingState? paging;

  /// Fetches the next page. Services install this so lists grow in place.
  final Future<YoutiPieListWrapper<T>> Function(ExecuteDetails? details)? nextPage;

  String? get continuation => paging?.continuation ?? _continuation;

  int get length => items.length;
  bool get isEmpty => items.isEmpty;
  bool get canFetchNext => nextPage != null && continuation != null;

  Future<bool> fetchNext() => fetchNextFunction(null);

  Future<bool> fetchNextFunction(ExecuteDetails? details) async {
    final fetch = nextPage;
    final state = paging;
    if (fetch == null || state == null || state.continuation == null) return false;
    final next = await fetch(details);
    if (next.items.isEmpty) {
      state.continuation = null;
      return false;
    }
    try {
      items.addAll(next.items);
    } catch (_) {
      return false;
    }
    state.continuation = next.continuation;
    return true;
  }

  YoutiPieFetchAllRes? fetchAll({void Function()? onProgress, ExecuteDetails? details}) => null;

  Map<String, Object?> toMapRaw() => {
    'items': items.map((item) => item.toMap()).toList(),
    'cacheKey': cacheKey,
    'continuation': continuation,
  };

  @override
  Map<String, Object?> toMap() => toMapRaw();
}

mixin YoutiPieListSorterMixin<T extends MapSerializable> on YoutiPieListWrapper<T> {
  List<YoutiPieItemsSort> get itemsSort => const [];
  YoutiPieItemsSort? get customSort => null;

  Future<bool> fetchWithNewSort({required YoutiPieItemsSort sort, ExecuteDetails? details}) async => false;
}

enum YoutiPieFetchAllResType { alreadyDone, success, fail, inProgress, alreadyCanceled }

class YoutiPieFetchAllRes {
  const YoutiPieFetchAllRes();

  bool get isExecuting => false;
  Future<YoutiPieFetchAllResType> get result async => YoutiPieFetchAllResType.alreadyDone;
  void cancel() {}
}
