import 'package:equity_tracker/features/payment_capture/domain/models/capture_rule.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/global_keyword_policy.dart';
import 'package:equity_tracker/features/payment_capture/domain/models/match_policy.dart';

const List<String> defaultGlobalExcludeKeywords = [
  '驗證碼',
  'OTP',
  '動態密碼',
  '登入',
  '帳單',
  '繳費',
  '應繳',
  '最低應繳',
  '自動扣繳',
  '失敗',
  '未成功',
  '取消',
  '退款',
  '退貨',
  '優惠',
  '活動',
  '抽獎',
  '行銷',
  '廣告',
];

const List<String> defaultGlobalBodyKeywords = [
  '消費',
  '刷卡',
  '授權',
  '交易',
  '付款',
  '支付',
  '扣款',
  'NT\$',
  'TWD',
  '元',
];

const GlobalKeywordPolicy defaultGlobalKeywordPolicy = GlobalKeywordPolicy(
  bodyKeywords: defaultGlobalBodyKeywords,
  excludeKeywords: defaultGlobalExcludeKeywords,
);

/// 預設擷取規則（共用收錄／排除字皆由 [defaultGlobalKeywordPolicy] 統一管理，
/// 各規則僅保留專屬特例關鍵字）
final List<CaptureRule> defaultCaptureRules = [
  const CaptureRule(
    id: 'preset_esun',
    name: '玉山銀行',
    packageNames: [
      'com.esunbank',
      'com.esunbank.ESUNWALLET',
      'com.esunbank.ewallet',
      'com.esunbank.android',
    ],
    titleKeywords: ['玉山', 'ESUN', '玉山Wallet'],
    transactionTitle: '玉山銀行刷卡',
  ),
  const CaptureRule(
    id: 'preset_cathay',
    name: '國泰世華',
    packageNames: [
      'com.cathaybk.mymobibank.android',
      'com.cathaybk.koko.android',
    ],
    titleKeywords: ['國泰世華', 'CUBE', 'KOKO'],
    transactionTitle: '國泰世華刷卡',
  ),
  const CaptureRule(
    id: 'preset_ctbc',
    name: '中國信託',
    packageNames: ['com.chinatrust.mobilebank'],
    titleKeywords: ['中國信託', '中信', 'CTBC'],
    transactionTitle: '中國信託刷卡',
  ),
  const CaptureRule(
    id: 'preset_taishin',
    name: '台新銀行',
    packageNames: [
      'tw.com.taishinbank.mobile',
      'tw.com.taishinbank.richart',
    ],
    titleKeywords: ['台新', 'Richart', 'Taishin'],
    transactionTitle: '台新銀行刷卡',
  ),
  const CaptureRule(
    id: 'preset_fubon',
    name: '台北富邦',
    packageNames: ['com.fubon.mbank'],
    titleKeywords: ['台北富邦', '富邦', 'Fubon'],
    transactionTitle: '富邦銀行刷卡',
  ),
  const CaptureRule(
    id: 'preset_sinopac',
    name: '永豐銀行',
    packageNames: [
      'com.sinopac.mwallet',
      'com.sinopac.dawho',
    ],
    titleKeywords: ['永豐', 'DAWHO', '大戶'],
    transactionTitle: '永豐銀行刷卡',
  ),
  const CaptureRule(
    id: 'preset_ubot',
    name: '聯邦銀行',
    packageNames: ['com.ubot.mbank'],
    titleKeywords: ['聯邦', 'UBOT'],
    transactionTitle: '聯邦銀行刷卡',
  ),
  const CaptureRule(
    id: 'preset_linepay',
    name: 'LINE Pay',
    matchPolicy: MatchPolicy.packageAndTitle,
    packageNames: [
      'jp.naver.line.android',
      'com.linepayplus.mobileapp',
    ],
    titleKeywords: ['LINE Pay', 'LINE 錢包', 'LINE 錢包通知'],
    bodyKeywords: ['扣款成功', '付款完成'],
    transactionTitle: 'LINE Pay 消費',
  ),
  const CaptureRule(
    id: 'preset_jkopay',
    name: '街口支付',
    packageNames: ['com.jkos.app'],
    titleKeywords: ['街口支付', '街口', 'JKOPAY'],
    transactionTitle: '街口支付消費',
  ),
  const CaptureRule(
    id: 'preset_pxpayplus',
    name: '全支付',
    packageNames: [
      'com.pxpayplus.wallet',
      'com.pxmart.pxmartapp',
    ],
    titleKeywords: ['全支付', 'PXPay Plus'],
    transactionTitle: '全支付消費',
  ),
  const CaptureRule(
    id: 'preset_taiwanpay',
    name: '台灣 Pay',
    packageNames: ['tw.com.twmp.mwallet'],
    titleKeywords: ['台灣Pay', '台灣 Pay', 'Taiwan Pay'],
    transactionTitle: '台灣 Pay 消費',
  ),
];
