import 'dart:async';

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

  /// Pages the list until it is exhausted. Returns null when there is nothing
  /// left to fetch, so callers can distinguish "already complete" from a run.
  YoutiPieFetchAllRes? fetchAll({void Function()? onProgress, ExecuteDetails? details}) {
    if (!canFetchNext) return null;
    return YoutiPieFetchAllRes._run((isCanceled) async {
      var pages = 0;
      while (!isCanceled() && canFetchNext) {
        final fetched = await fetchNextFunction(details);
        if (!fetched) break;
        pages++;
        onProgress?.call();
      }
      return pages == 0 ? YoutiPieFetchAllResType.alreadyDone : YoutiPieFetchAllResType.success;
    });
  }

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
  YoutiPieFetchAllRes._(this._result, this._cancel);

  final Future<YoutiPieFetchAllResType> _result;
  final void Function() _cancel;
  bool _isExecuting = true;

  static YoutiPieFetchAllRes _run(Future<YoutiPieFetchAllResType> Function(bool Function() isCanceled) body) {
    var canceled = false;
    final completer = Completer<YoutiPieFetchAllResType>();
    final res = YoutiPieFetchAllRes._(completer.future, () => canceled = true);
    Future.microtask(() async {
      YoutiPieFetchAllResType type;
      try {
        type = await body(() => canceled);
      } catch (_) {
        type = YoutiPieFetchAllResType.fail;
      }
      res._isExecuting = false;
      completer.complete(canceled ? YoutiPieFetchAllResType.alreadyCanceled : type);
    });
    return res;
  }

  bool get isExecuting => _isExecuting;
  Future<YoutiPieFetchAllResType> get result => _result;
  void cancel() => _cancel();
}
