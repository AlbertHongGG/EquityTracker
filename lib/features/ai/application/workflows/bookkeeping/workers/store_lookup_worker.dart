import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/bookkeeping_state.dart';
import 'package:equity_tracker/features/ai/application/workflows/bookkeeping/workers/i_bookkeeping_worker.dart';
import 'package:equity_tracker/features/ai/domain/workflows/workflow_step_result.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/store_lookup_agent/store_lookup_agent.dart';
import 'package:equity_tracker/features/ai/infrastructure/map/i_map_search_service.dart';

class StoreLookupWorker implements IBookkeepingWorker {
  final StoreLookupAgent storeLookupAgent;
  final IMapSearchService mapSearchService;
  final bool isGoogleMapEnabled;

  StoreLookupWorker(
    this.storeLookupAgent,
    this.mapSearchService, {
    required this.isGoogleMapEnabled,
  });

  @override
  Future<bool> requiresProcessing(BookkeepingRecord record) async {
    if (record.isResolved || record.storeResolvedByUser) {
      return false;
    }

    final data = record.data;
    if ((data.store == null || data.store!.isEmpty) &&
        (data.locationClue == null || data.locationClue!.isEmpty)) {
      return false;
    }

    if (record.currentStoreLookupKey == record.lastStoreLookupKey) {
      return false;
    }

    return true;
  }

  @override
  Future<BookkeepingWorkerOutcome> process(
    BookkeepingRecord record,
    BookkeepingContext context, {
    void Function(String)? onProgress,
  }) async {
    final data = record.data;
    onProgress?.call('處理第 ${context.recordIndex + 1} 筆商品: ${data.item}');

    final hintDisplay =
        (data.store == null || data.store!.isEmpty) ? '可能的線索' : data.store;
    onProgress?.call('查詢店家名稱: $hintDisplay...');

    final fullQueryParts = [data.locationClue, data.store, data.item]
        .where((s) => s != null && s.isNotEmpty)
        .toList();
    final fullQueryStr = fullQueryParts.join(' ').trim();

    final relaxedQueryParts = [data.locationClue, data.store]
        .where((s) => s != null && s.isNotEmpty)
        .toList();
    final relaxedQueryStr = relaxedQueryParts.join(' ').trim();

    StoreLookupResult finalLookupResponse;
    List<StoreSearchResult> searchResults = [];

    if (!isGoogleMapEnabled) {
      onProgress?.call('Google Map 查詢未啟用，交由 AI 直接推斷');
      finalLookupResponse = await storeLookupAgent.execute(
        StoreLookupInput(
          originalText: context.originalText,
          hint: data.store ?? '',
          location: data.locationClue ?? '',
          item: data.item ?? '',
          searchResults: const [],
        ),
      );
    } else if (fullQueryStr.isNotEmpty) {
      searchResults = await mapSearchService.search(fullQueryStr);
      if (searchResults.isEmpty) {
        onProgress?.call('Google Map 查無結果，交由 AI 直接推斷');
      } else {
        onProgress?.call('Google Map 找到 ${searchResults.length} 筆可能店家，交由 AI 篩選');
      }

      finalLookupResponse = await storeLookupAgent.execute(
        StoreLookupInput(
          originalText: context.originalText,
          hint: data.store ?? '',
          location: data.locationClue ?? '',
          item: data.item ?? '',
          searchResults: searchResults,
        ),
      );

      if (!finalLookupResponse.isCertain &&
          (finalLookupResponse.options == null ||
              finalLookupResponse.options!.isEmpty) &&
          data.item != null &&
          data.item!.isNotEmpty &&
          relaxedQueryStr.isNotEmpty &&
          relaxedQueryStr != fullQueryStr) {
        onProgress?.call('AI 判定地圖結果不符，嘗試移除品項名稱進行擴大搜尋...');
        searchResults = await mapSearchService.search(relaxedQueryStr);
        if (searchResults.isNotEmpty) {
          onProgress?.call('擴大搜尋找到 ${searchResults.length} 筆可能店家，交由 AI 再次篩選');
          finalLookupResponse = await storeLookupAgent.execute(
            StoreLookupInput(
              originalText: context.originalText,
              hint: data.store ?? '',
              location: data.locationClue ?? '',
              item: data.item ?? '',
              searchResults: searchResults,
            ),
          );
        }
      }
    } else {
      onProgress?.call('無足夠線索查詢地圖，交由 AI 推斷');
      finalLookupResponse = await storeLookupAgent.execute(
        StoreLookupInput(
          originalText: context.originalText,
          hint: data.store ?? '',
          location: data.locationClue ?? '',
          item: data.item ?? '',
          searchResults: const [],
        ),
      );
    }

    if (finalLookupResponse.isCertain &&
        finalLookupResponse.storeName != null &&
        finalLookupResponse.storeName!.isNotEmpty) {
      final resolvedStore = finalLookupResponse.storeName!;
      onProgress?.call('確認店家名稱為: $resolvedStore');
      final updated = record.copyWith(
        data: data.copyWith(store: resolvedStore),
        lastStoreLookupKey: '${data.locationClue}|$resolvedStore',
      );
      return WorkerRecordUpdated(updated);
    }

    final options = finalLookupResponse.options ?? const [];
    final recordWithLookup = record.copyWith(
      lastStoreLookupKey: record.currentStoreLookupKey,
    );

    final updatedRecords = List<BookkeepingRecord>.from(context.allRecords);
    updatedRecords[context.recordIndex] = recordWithLookup;

    final message = options.isEmpty
        ? '請問「${data.item ?? data.store ?? '未知項目'}」是在哪家店消費的？請直接輸入：'
        : '請問「${data.item ?? data.store ?? '未知項目'}」是在哪家店消費的？';

    return WorkerSuspended(
      WorkflowRequiresInput(
        StoreSelectionSuspendedState(
          recordIndex: context.recordIndex,
          records: List<BookkeepingRecord>.unmodifiable(updatedRecords),
          originalText: context.originalText,
          options: options,
          message: message,
        ),
      ),
    );
  }
}
