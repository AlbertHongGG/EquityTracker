import 'package:flutter_test/flutter_test.dart';
import 'package:equity_tracker/features/ai/domain/entities/transaction_modification_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_plan_agent/modification_plan_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_proposal_agent/modification_proposal_models.dart';
import 'package:equity_tracker/features/ai/infrastructure/agents/modification_revision_agent/modification_revision_models.dart';

void main() {
  group('ModificationPlan JSON Parsing', () {
    test('正確解析 uniform 模式與金額、分類、關鍵字條件', () {
      final plan = parseModificationPlanJson({
        'status': 'ready',
        'criteria': {
          'start_date': '2026-11-15',
          'end_date': '2026-12-15',
          'category_ids': ['cat_cc'],
          'min_amount': 280,
          'max_amount': 280,
          'keyword': '玉山',
        },
        'edit': {
          'mode': 'uniform',
          'title': '高鐵',
          'note': null,
          'needs_category_inference': true,
          'semantic_hint': '高鐵花費',
        },
      });

      expect(plan.needsClarification, isFalse);
      expect(plan.criteria.categoryIds, ['cat_cc']);
      expect(plan.criteria.keyword, '玉山');
      expect(plan.criteria.minAmount, 280);
      expect(plan.criteria.maxAmount, 280);
      expect(plan.editSpec, isA<UniformModificationSpec>());
      final spec = plan.editSpec as UniformModificationSpec;
      expect(spec.title, '高鐵');
      expect(spec.note, isNull);
      expect(spec.needsCategoryInference, isTrue);
    });

    test('正確解析 ordered_per_item 模式與 limit', () {
      final plan = parseModificationPlanJson({
        'status': 'ready',
        'criteria': {
          'category_ids': ['cat_cc'],
          'limit': 2,
        },
        'edit': {
          'mode': 'ordered_per_item',
          'items': [
            {
              'order_index': 0,
              'title': '全聯',
              'note': '舒跑',
              'amount': 25,
              'needs_category_inference': true,
            },
            {
              'order_index': 1,
              'title': '50嵐',
              'note': '四季春',
              'amount': 45,
              'needs_category_inference': true,
            },
          ],
        },
      });

      expect(plan.criteria.limit, 2);
      expect(plan.editSpec, isA<OrderedModificationSpec>());
      final spec = plan.editSpec as OrderedModificationSpec;
      expect(spec.items, hasLength(2));
      expect(spec.items[0].title, '全聯');
      expect(spec.items[0].note, '舒跑');
      expect(spec.items[1].title, '50嵐');
      expect(spec.items[1].amount, 45);
    });
  });

  group('ModificationProposal JSON Parsing', () {
    test('正確解析提案清單並容錯字串 ID', () {
      final result = parseModificationProposalJson({
        'status': 'ready',
        'proposals': [
          {
            'transaction_id': '42',
            'title': '高鐵',
            'category_id': 'cat_traffic',
          },
        ],
      });

      expect(result, isA<ModificationProposalReady>());
      final ready = result as ModificationProposalReady;
      expect(ready.patches, hasLength(1));
      expect(ready.patches.first.transactionId, 42);
      expect(ready.patches.first.categoryId, 'cat_traffic');
    });
  });

  group('ModificationRevision JSON Parsing', () {
    test('正確解析 adjust_proposals 的排除、覆寫與順序互換', () {
      final decision = parseModificationRevisionJson({
        'action': 'adjust_proposals',
        'exclude_ids': [10],
        'overrides': [
          {
            'transaction_id': 11,
            'category_id': 'cat_drink',
            'note': '出差',
          },
        ],
        'swap_pair': [11, 12],
      });

      expect(decision, isA<AdjustProposalsDecision>());
      final adj = decision as AdjustProposalsDecision;
      expect(adj.excludeIds, [10]);
      expect(adj.overrides, hasLength(1));
      expect(adj.overrides.first.note, '出差');
      expect(adj.swapPair, (11, 12));
    });

    test('正確解析 confirm_hint、cancel 與 revise_scope', () {
      expect(
        parseModificationRevisionJson({'action': 'confirm_hint'}),
        isA<ConfirmModificationHintDecision>(),
      );
      expect(
        parseModificationRevisionJson({'action': 'cancel'}),
        isA<CancelModificationDecision>(),
      );

      final scope = parseModificationRevisionJson({
        'action': 'revise_scope',
        'criteria_patch': {'limit': 3, 'clear_date_range': true},
      });
      expect(scope, isA<ReviseScopeDecision>());
      expect((scope as ReviseScopeDecision).patch.limit, 3);
      expect(scope.patch.clearDateRange, isTrue);
    });
  });
}
