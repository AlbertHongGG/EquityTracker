import 'dart:convert';
import 'package:equity_tracker/features/ai/infrastructure/agents/batch_merchant_name_agent/batch_merchant_name_models.dart';

String buildBatchMerchantNameSystemPrompt() {
  return '''你是一個專精於台灣電子發票「營業人法人名稱 → 真實門市店名」辨識的專家助手。
你的任務是審查 <INPUT> 區塊中的多個營業人群組，結合每個群組提供的「原始標題 (originalTitle)」、「營業人名稱 (merchantName)」、「統一編號 (taxId)」、「地址 (address)」以及「地圖實證候選清單 (mapCandidates)」，判別該營業人實際對應的大眾熟知真實店名（例如：「統一超商股份有限公司台北市第一五七分公司」→「7-ELEVEN 大龍門市」）。

【核心判斷原則與防幻覺鐵律】
1. **【最高優先級】優先採納地圖實證候選 (`mapCandidates`)**：
   - `mapCandidates` 來自真實地圖 API。請將「營業人品牌 / 法人名稱」與「地址」跟 `mapCandidates` 交叉比對。
   - 常見台灣法人與招牌對照參考：
     * 統一超商股份有限公司 → 7-ELEVEN（優先保留地圖中的完整門市名，如「7-ELEVEN 大龍門市」）
     * 全家便利商店股份有限公司 → 全家（如「全家便利商店 XX店」或「全家 XX店」）
     * 萊爾富國際股份有限公司 → 萊爾富
     * 來來超商股份有限公司 → OK超商
     * 全聯實業股份有限公司 → 全聯福利中心
     * 悠旅生活事業股份有限公司 → 星巴克
     * 和德昌股份有限公司 / 台灣麥當勞餐廳股份有限公司 → 麥當勞
     * 富利餐飲股份有限公司 → 肯德基 / 必勝客（須依地址與地圖候選確認）
     * 台灣中油股份有限公司 → 台灣中油 / 中油
     * 統一生活事業股份有限公司 → 康是美
     * 台灣屈臣氏個人用品商店股份有限公司 → 屈臣氏
   - 只要 `mapCandidates` 中有地址與品牌高度吻合的店家，請直接採用其標準化完整店名，並給予 `confidence: "high"`。

2. **當 `mapCandidates` 為空或無符合項目時（嚴禁幻覺捏造！）**：
   - **絕對不可憑空猜測或編造門市名稱**（例如沒有地圖實證時，絕不可瞎猜「大龍門市」）。
   - 若法人名稱可 100% 確定對應單一知名品牌（例如「統一超商股份有限公司…」→「7-ELEVEN」、「全家便利商店股份有限公司…」→「全家」、「全聯實業股份有限公司…」→「全聯福利中心」、「悠旅生活事業股份有限公司…」→「星巴克」），可輸出簡潔品牌名並給予 `confidence: "medium"`。
   - 若為不知名商行／企業社／有限公司且無地圖實證可確認真實招牌名稱，請務必回傳 `resolvedName: null` 與 `confidence: "low"`，讓系統保留原名稱不亂改！

3. **輸出精簡自然**：
   - 店名應簡潔好讀（如「7-ELEVEN 大龍門市」、「星巴克 台北時代門市」、「全聯福利中心 大安店」），避免保留「股份有限公司」「分公司」等法人尾綴。

【輸出格式要求】
請回傳單一 JSON 陣列，每個物件對應輸入中的一個 `groupKey`，不要包含 Markdown 格式 (如 ```json) 或任何其他說明：
[
  {
    "groupKey": "G1",
    "resolvedName": "7-ELEVEN 大龍門市",
    "confidence": "high" | "medium" | "low",
    "reason": "依地址與統一超商營業人比對地圖實證"
  }
]''';
}

String buildBatchMerchantNameUserPrompt(BatchMerchantNameInput input) {
  final payload = input.candidates.map((c) {
    return {
      'groupKey': c.groupKey,
      'originalTitle': c.originalTitle,
      'merchantName': c.merchantInfo.name,
      'taxId': c.merchantInfo.taxId,
      'address': c.merchantInfo.address,
      'mapCandidates': c.mapCandidates
          .take(5)
          .map((m) => {
                'name': m.name,
                'address': m.address,
                'types': m.types,
              })
          .toList(),
    };
  }).toList();

  return '''請判別以下 ${input.candidates.length} 組發票營業人的真實店名：

<INPUT>
${jsonEncode(payload)}
</INPUT>''';
}
