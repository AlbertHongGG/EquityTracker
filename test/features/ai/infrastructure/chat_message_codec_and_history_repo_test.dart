import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/core/currency/money.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_merchant_info.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_summary.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_update.dart';
import 'package:equity_tracker/features/ai/domain/entities/ai_transaction_view_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/category_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/chat_message.dart';
import 'package:equity_tracker/features/ai/domain/entities/ledger_report_card_data.dart';
import 'package:equity_tracker/features/ai/domain/entities/title_correction_item.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/chat_message_codec.dart';
import 'package:equity_tracker/features/ai/infrastructure/persistence/file_ai_chat_history_repository.dart';

void main() {
  group('ChatMessageCodec', () {
    test('完整往返序列化全部 6 種附件與多類型訊息無失真', () {
      final baseDate = DateTime(2026, 12, 16, 14, 30);
      final summary = AITransactionSummary(
        id: 101,
        title: '全聯福利中心',
        note: '鮮奶',
        money: Money(minorUnits: 85, currencyCode: 'TWD'),
        categoryId: 'cat_food',
        date: baseDate,
        merchantInfo: const AIMerchantInfo(
          name: '全聯實業',
          taxId: '16740494',
          address: '新竹市東區',
        ),
      );

      final messages = <ChatMessage>[
        ChatMessage(
          id: 'm1',
          text: '午餐 120',
          type: ChatMessageType.user,
          timestamp: baseDate,
        ),
        ChatMessage(
          id: 'm2',
          text: '已新增換匯與支出',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: CreatedTransactionsAttachment([
            AITransactionViewItem(
              id: 1,
              title: '換匯',
              note: '日幣',
              money: Money(minorUnits: 10000, currencyCode: 'TWD'),
              exchangeReceivedMoney: Money(minorUnits: 45000, currencyCode: 'JPY'),
              date: baseDate,
              type: TransactionType.exchange,
            ),
          ]),
        ),
        ChatMessage(
          id: 'm3',
          text: '類別矯正完成',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: CategoryCorrectionAttachment([
            CategoryCorrectionItem(
              transactionId: 2,
              title: '50嵐',
              note: '四季春',
              money: Money(minorUnits: 45, currencyCode: 'TWD'),
              date: baseDate,
              oldCategoryId: 'cat_inv',
              oldCategoryName: '發票',
              newCategoryId: 'cat_drink',
              newCategoryName: '飲料',
            ),
          ]),
        ),
        ChatMessage(
          id: 'm4',
          text: '店名修正完成',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: TitleCorrectionAttachment([
            TitleCorrectionItem(
              transactionId: 3,
              oldTitle: '統康生活事業',
              newTitle: '家樂福超市',
              note: '餅乾',
              money: Money(minorUnits: 30, currencyCode: 'TWD'),
              categoryId: 'cat_food',
              date: baseDate,
              reason: '品牌正規化',
            ),
          ]),
        ),
        ChatMessage(
          id: 'm5',
          text: '已刪除 1 筆',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: DeletedTransactionsAttachment(
            items: [summary],
            totalAmountSummary: 'NT\$85',
          ),
        ),
        ChatMessage(
          id: 'm6',
          text: '本月共喝 3 次',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: LedgerQueryResultAttachment(
            subjectLabel: '50嵐',
            badgeText: '偶爾',
            summaryStats: const [LedgerStatCell(label: '累計次數', value: '3 次')],
            monthlyTrend: const [
              LedgerMonthlyBar(monthLabel: '12月', count: 3, ratio: 1.0),
            ],
            anchorRecords: [
              LedgerTaggedRecord(
                tags: const ['首次', '最近'],
                relativeTimeLabel: '今天',
                transaction: summary,
              ),
            ],
          ),
        ),
        ChatMessage(
          id: 'm7',
          text: '已修改 1 筆',
          type: ChatMessageType.ai,
          timestamp: baseDate,
          payload: ModifiedTransactionsAttachment([
            TransactionModificationProposal(
              transactionId: 101,
              before: summary,
              beforeCategoryName: '信用卡',
              afterCategoryName: '交通',
              update: AITransactionUpdate(
                transactionId: 101,
                title: '高鐵',
                categoryId: 'cat_traffic',
                money: Money(minorUnits: 280, currencyCode: 'TWD'),
              ),
              changedFields: const {
                ModificationField.title,
                ModificationField.category,
                ModificationField.amount,
              },
            ),
          ]),
        ),
        ChatMessage(
          id: 'm8',
          text: '連線逾時',
          type: ChatMessageType.error,
          timestamp: baseDate,
        ),
      ];

      final encoded = ChatMessageCodec.encodeList(messages);
      final decoded = ChatMessageCodec.decodeList(encoded);

      expect(decoded, hasLength(messages.length));
      expect(decoded[0].type, ChatMessageType.user);
      expect(decoded[0].text, '午餐 120');

      final p1 = decoded[1].payload as CreatedTransactionsAttachment;
      expect(p1.items.single.isExchange, isTrue);
      expect(p1.items.single.exchangeReceivedMoney?.currencyCode, 'JPY');

      final p2 = decoded[2].payload as CategoryCorrectionAttachment;
      expect(p2.items.single.newCategoryName, '飲料');

      final p3 = decoded[3].payload as TitleCorrectionAttachment;
      expect(p3.items.single.newTitle, '家樂福超市');

      final p4 = decoded[4].payload as DeletedTransactionsAttachment;
      expect(p4.totalAmountSummary, 'NT\$85');
      expect(p4.items.single.merchantInfo.taxId, '16740494');

      final p5 = decoded[5].payload as LedgerQueryResultAttachment;
      expect(p5.subjectLabel, '50嵐');
      expect(p5.anchorRecords.single.combinedTagLabel, '首次 · 最近');

      final p6 = decoded[6].payload as ModifiedTransactionsAttachment;
      expect(p6.proposals.single.afterTitle, '高鐵');
      expect(
        p6.proposals.single.changedFields,
        containsAll([ModificationField.title, ModificationField.category]),
      );

      expect(decoded[7].type, ChatMessageType.error);
    });

    test('壞 JSON 或單筆損毀時安全容錯不崩潰', () {
      expect(ChatMessageCodec.decodeList('{broken'), isEmpty);
      final mixed = ChatMessageCodec.decodeList(
        '{"version":1,"messages":[{"id":"bad"},{"id":"ok","text":"hi","type":"user","timestamp":"2026-12-17T10:00:00.000"}]}',
      );
      expect(mixed, hasLength(1));
      expect(mixed.single.id, 'ok');
    });
  });

  group('FileAiChatHistoryRepository', () {
    late Directory tempDir;
    late FileAiChatHistoryRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ai_chat_history_test_');
      repo = FileAiChatHistoryRepository(
        baseDirectoryProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('支援序列化併發寫入、重載還原與徹底清空檔案', () async {
      final msg1 = ChatMessage(
        id: '1',
        text: '第一句',
        type: ChatMessageType.user,
      );
      final msg2 = ChatMessage(
        id: '2',
        text: '第二句',
        type: ChatMessageType.ai,
      );

      // 連續並發寫入不競態
      await Future.wait([
        repo.saveMessages([msg1]),
        repo.saveMessages([msg1, msg2]),
      ]);

      final reloaded = await repo.loadMessages();
      expect(reloaded.map((m) => m.text).toList(), ['第一句', '第二句']);

      await repo.clearMessages();
      expect(await repo.loadMessages(), isEmpty);
    });
  });
}
