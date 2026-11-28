import 'package:equity_tracker/features/transaction/data/merchant_info.dart';

/// 交易明細草稿 (TransactionDetailsDraft)
/// 封裝表單抽屜編輯之註解與營業人資訊，供 UI 與 Controller 之間原子傳遞。
class TransactionDetailsDraft {
  final String note;
  final MerchantInfo merchantInfo;

  const TransactionDetailsDraft({
    this.note = '',
    this.merchantInfo = const MerchantInfo.empty(),
  });

  TransactionDetailsDraft get normalized => TransactionDetailsDraft(
        note: note.trim(),
        merchantInfo: merchantInfo.normalized,
      );

  bool get hasAnyValue => note.trim().isNotEmpty || merchantInfo.isNotEmpty;

  int get filledCount =>
      (note.trim().isNotEmpty ? 1 : 0) + merchantInfo.filledCount;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TransactionDetailsDraft &&
        other.note == note &&
        other.merchantInfo == merchantInfo;
  }

  @override
  int get hashCode => Object.hash(note, merchantInfo);
}
