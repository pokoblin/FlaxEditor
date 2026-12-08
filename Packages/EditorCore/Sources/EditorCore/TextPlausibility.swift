import Foundation

/// 用来判断“按某种编码解出来的文字像不像正常文字”。
/// 只看非 ASCII 字符：常用汉字、假名、常用谚文、中日韩标点、西文带调字母算正常，
/// 生僻字、半角片假名、私用区、控制符、替换符算可疑。返回 0…1，越大越像正常文字。
public enum TextPlausibility {
    public static func score(_ text: String, sampleLimit: Int = 200_000) -> Double {
        var total = 0.0
        var good = 0.0
        var count = 0
        for scalar in text.unicodeScalars {
            count += 1
            if count > sampleLimit { break }
            let value = scalar.value
            if value < 0x80 {
                // ASCII 控制符（除常见空白）明显不对
                if value < 0x20, value != 0x09, value != 0x0A, value != 0x0D, value != 0x0C {
                    total += 1
                }
                continue
            }
            total += 1
            good += weight(scalar)
        }
        return total == 0 ? 1 : good / total
    }

    static func weight(_ scalar: Unicode.Scalar) -> Double {
        let value = scalar.value
        switch value {
        case 0x80...0x9F, 0xFFFD, 0xE000...0xF8FF, 0xF0000...0x10FFFF:
            return 0
        case 0x4E00...0x9FFF:
            return commonHan.contains(scalar) ? 1 : 0.45
        case 0x3400...0x4DBF, 0x20000...0x2FFFF:
            return 0.05
        case 0x3040...0x30FF:
            return 1
        case 0xAC00...0xD7A3:
            return commonHangul.contains(scalar) ? 1 : 0.5
        case 0x3000...0x303F, 0xFF01...0xFF5E:
            return 1
        case 0xFF61...0xFF9F:
            return 0.15
        case 0x00A0...0x017F:
            return 0.75
        case 0x2010...0x206F, 0x2190...0x21FF, 0x2460...0x24FF, 0x25A0...0x25FF:
            return 0.8
        case 0x2500...0x257F:
            return 0.5
        case 0x0370...0x04FF:
            return 0.6
        default:
            return 0.25
        }
    }

    /// 常用汉字（简繁）
    static let commonHan: Set<Unicode.Scalar> = Set("""
    的一是不了人我在有他这中大来上国个到说们为子和你地出道也时年得就那要下以生会自着去之过家学对可她里后小么心多天而能好都然没日于起还发成事只作当想看文无开手十用主行方又如前所本见经头面公同三已老从动两长知民样现分将外但身些与高意进把法此实回二理美点月明其种声全工己话儿者向情部正名定女问力机给等几很业最间新什打便位因重被走电四第门相次东政海口使教西再平真听世气信北少关并内加化由却代军产入先山五太水万市眼体别处总才场师书比住员九笑性通目华报立马命张活难神数件安表原车白应路期叫死常提感金何更反合放做系计或司利受光王果亲界及今京务制解各任至清物台象记边共风战干接它许八特觉望直服毛林题建南度统色字请交爱让认算论百吃义科怎元社术结六功指思非流每青管夫连远资队跟带花快条院变联言权往展该领传近留红治决周保达办运武半候七必城父强步完革深区即求品士转量空甚众技轻程告江语英基派满式李息写呢识极令黄德收脸钱党倒未持取设始版双历越史商千片容研像找友孩站广改议形委早房音火际则首单据导影失拿网香似斯专石若兵弟谁校读志飞观争究包组造落视济喜离虽坐集编宝谈府拉黑且随格尽剑讲布杀微怕母调局根曾准团段终乐切级克精哪官示冷域
    這來國個說們為會著過學對裡後麼沒於還發當開見經頭動兩長樣現將與實點種聲話兒問機給幾業間電門東無關並內卻軍產萬體別處總場師書員華報馬張難數應車親務製記邊風戰乾覺題統請愛讓認論義術結條連遠資隊帶變聯權該領傳紅決達辦區轉眾輕語滿寫識極黃臉錢黨設雙歷廣議際單據導網專誰讀飛觀爭組視濟離雖編寶談隨盡劍講殺調準團終樂級
    件文字体表示用名前情報処理設定変更追加削除保存開始終了確認入力出力画面選択検索置換実行状態結果値数量最大小時間日付年月週曜番号可能必要使記録登録会社員様担当部署
    """.unicodeScalars.filter { $0.value >= 0x4E00 })

    /// 常用谚文音节
    static let commonHangul: Set<Unicode.Scalar> = Set("""
    이다는의에하고을가로서지한기리나사도니대게아자인수어있해들시상정를그보면라으요것주전부거일문야만되했생마없내성용여화경동국과모제우소계방신관습비세실발무원공분장중오미외회금결통행연위특조물개진각저점명불입작업학함려간료번선받될데까및
    """.unicodeScalars.filter { $0.value >= 0xAC00 })
}
