import 'package:flutter/material.dart';
import 'package:equity_tracker/core/enums/frequency.dart';
import 'package:equity_tracker/core/enums/transaction_type.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';
import 'package:equity_tracker/features/transaction/data/transaction_repository.dart';

class ProcessRecurringTransactionsUseCase {
  final TransactionRepository _repository;

  ProcessRecurringTransactionsUseCase(this._repository);

  bool _isProcessing = false;

  Future<List<TransactionModel>> execute({
    required bool isNotionSyncEnabled,
  }) async {
    if (_isProcessing) return [];
    _isProcessing = true;
    try {
      final List<TransactionModel> generatedTransactions = [];
      final recurringList = await _repository.getEnabledRecurringTransactions();
      final now = DateTime.now();

      for (final recurring in recurringList) {
        DateTime nextDue = recurring.nextDueDate;
        final int hour = nextDue.hour;
        final int minute = nextDue.minute;
        int iterations = 0;

        while ((nextDue.isBefore(now) || nextDue.isAtSameMomentAs(now)) &&
            iterations < 50) {
          iterations++;

          final trimmedNote = recurring.note.trim();
          final newTransaction = recurring.type == TransactionType.income
              ? TransactionModel.income(
                  title: recurring.title,
                  money: recurring.money,
                  categoryId: recurring.categoryId,
                  date: nextDue,
                  note: trimmedNote.isNotEmpty ? trimmedNote : null,
                  merchantInfo: recurring.merchantInfo.normalized,
                )
              : TransactionModel.expense(
                  title: recurring.title,
                  money: recurring.money,
                  categoryId: recurring.categoryId,
                  date: nextDue,
                  note: trimmedNote.isNotEmpty ? trimmedNote : null,
                  merchantInfo: recurring.merchantInfo.normalized,
                );

          final insertedList = await _repository.batchInsertTransactions(
            [newTransaction],
            isNotionSyncEnabled: isNotionSyncEnabled,
          );
          if (insertedList.isNotEmpty) {
            generatedTransactions.add(insertedList.first);
          }

          final DateTime lastGenerated = nextDue;

          switch (recurring.frequency) {
            case Frequency.daily:
              nextDue = nextDue.add(const Duration(days: 1));
              break;
            case Frequency.weekly:
              nextDue = nextDue.add(const Duration(days: 7));
              break;
            case Frequency.monthly:
              var newMonth = nextDue.month + 1;
              var newYear = nextDue.year;
              if (newMonth > 12) {
                newMonth = 1;
                newYear++;
              }
              final targetDay = nextDue.day;
              final daysInNewMonth = DateUtils.getDaysInMonth(newYear, newMonth);
              final actualDay =
                  targetDay > daysInNewMonth ? daysInNewMonth : targetDay;
              nextDue = DateTime(newYear, newMonth, actualDay, hour, minute);
              break;
            case Frequency.yearly:
              final newYear = nextDue.year + 1;
              final targetDay = nextDue.day;
              final daysInNewMonth =
                  DateUtils.getDaysInMonth(newYear, nextDue.month);
              final actualDay =
                  targetDay > daysInNewMonth ? daysInNewMonth : targetDay;
              nextDue =
                  DateTime(newYear, nextDue.month, actualDay, hour, minute);
              break;
          }

          await _repository.updateRecurringTransaction(
            recurring.copyWith(
              lastGeneratedDate: lastGenerated,
              nextDueDate: nextDue,
            ),
          );
        }
      }

      return generatedTransactions;
    } finally {
      _isProcessing = false;
    }
  }
}
