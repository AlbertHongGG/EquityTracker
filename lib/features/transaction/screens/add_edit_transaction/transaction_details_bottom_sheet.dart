import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_handle.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_sheet_header.dart';
import 'package:equity_tracker/core/widgets/sheet/lens_wise_text_field.dart';
import 'package:equity_tracker/features/transaction/data/merchant_info.dart';
import 'package:equity_tracker/features/transaction/data/transaction_details_draft.dart';

/// 交易補充明細抽屜 (TransactionDetailsBottomSheet)
/// 集中管理選填欄位：註解、營業人、統一編號、地址。
/// 內部自行建立與銷毀控制器，僅於點擊確認按鈕時回傳正規化後的 [TransactionDetailsDraft]。
class TransactionDetailsBottomSheet extends StatefulWidget {
  final TransactionDetailsDraft initialDraft;

  const TransactionDetailsBottomSheet({
    super.key,
    required this.initialDraft,
  });

  static Future<TransactionDetailsDraft?> show({
    required BuildContext context,
    required TransactionDetailsDraft initialDraft,
  }) {
    return showModalBottomSheet<TransactionDetailsDraft>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => TransactionDetailsBottomSheet(initialDraft: initialDraft),
    );
  }

  @override
  State<TransactionDetailsBottomSheet> createState() =>
      _TransactionDetailsBottomSheetState();
}

class _TransactionDetailsBottomSheetState
    extends State<TransactionDetailsBottomSheet> {
  late final TextEditingController _noteController;
  late final TextEditingController _merchantNameController;
  late final TextEditingController _taxIdController;
  late final TextEditingController _addressController;

  @override
  void initState() {
    super.initState();
    final draft = widget.initialDraft;
    _noteController = TextEditingController(text: draft.note);
    _merchantNameController =
        TextEditingController(text: draft.merchantInfo.name ?? '');
    _taxIdController =
        TextEditingController(text: draft.merchantInfo.taxId ?? '');
    _addressController =
        TextEditingController(text: draft.merchantInfo.address ?? '');
  }

  @override
  void dispose() {
    _noteController.dispose();
    _merchantNameController.dispose();
    _taxIdController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _confirm() {
    final draft = TransactionDetailsDraft(
      note: _noteController.text,
      merchantInfo: MerchantInfo(
        name: _merchantNameController.text,
        taxId: _taxIdController.text,
        address: _addressController.text,
      ),
    ).normalized;
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LensWiseSheetHandle(isDark: isDark),
              LensWiseSheetHeader(
                title: '交易明細',
                isDark: isDark,
                onConfirm: _confirm,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24)
                      .copyWith(bottom: 32),
                  child: Column(
                    children: [
                      LensWiseTextField(
                        controller: _noteController,
                        label: '註解',
                        hint: '例如：停車費 x1',
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.newline,
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _merchantNameController,
                        label: '營業人',
                        hint: '例如：京站實業股份有限公司',
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _taxIdController,
                        label: '統一編號',
                        hint: '例如：12345678',
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(8),
                        ],
                      ),
                      const SizedBox(height: 14),
                      LensWiseTextField(
                        controller: _addressController,
                        label: '地址',
                        hint: '例如：台北市大同區承德路一段1號',
                        minLines: 1,
                        maxLines: 2,
                        textInputAction: TextInputAction.done,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
