// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct FeedbackStrings {
    let sectionTitle: String
    let openButton: String
    let windowTitle: String
    let bugTitle: String
    let featureTitle: String
    let bugPlaceholder: String
    let featurePlaceholder: String
    let charactersFormat: String
    let includeDiagnostics: String
    let includeDiagnosticsCaption: String
    let privacyNote: String
    let sending: String
    let done: String
    let commandBug: String
    let commandFeature: String
    let commandSubtitle: String
    var cancel: String = "Cancel"
    var subjectLabel: String = "Subject"
    var bugSubjectPlaceholder: String = "Short summary of the bug"
    var featureSubjectPlaceholder: String = "Short summary of the feature"
    var bugMessageLabel: String = "Issue details"
    var featureMessageLabel: String = "Feature details"
}

extension FeatureStrings {
    static func feedback(_ language: AppLanguage) -> FeedbackStrings {
        var base: FeedbackStrings
        switch language {
        case .enUS: base = .enUS
        case .ptBR: base = .ptBR
        case .tr: base = .tr
        case .ru: base = .ru
        case .es: base = .es
        case .sk: base = .sk
        case .de: base = .de
        case .fr: base = .fr
        case .it: base = .it
        case .ja: base = .ja
        case .ko: base = .ko
        case .zhHans: base = .zhHans
        case .zhTW: base = .zhTW
        case .zhHK: base = .zhHK
        case .uk: base = .uk
        }
        switch language {
        case .enUS:
            base.cancel = "Cancel"
            base.subjectLabel = "Subject"
            base.bugSubjectPlaceholder = "Short summary of the bug"
            base.featureSubjectPlaceholder = "Short summary of the feature"
            base.bugMessageLabel = "Issue details"
            base.featureMessageLabel = "Feature details"
        case .ptBR:
            base.cancel = "Cancelar"
            base.subjectLabel = "Assunto"
            base.bugSubjectPlaceholder = "Breve resumo do bug"
            base.featureSubjectPlaceholder = "Breve resumo do recurso"
            base.bugMessageLabel = "Detalhes do problema"
            base.featureMessageLabel = "Detalhes do recurso"
        case .tr:
            base.cancel = "İptal"
            base.subjectLabel = "Konu"
            base.bugSubjectPlaceholder = "Hatanın kısa özeti"
            base.featureSubjectPlaceholder = "Özelliğin kısa özeti"
            base.bugMessageLabel = "Sorunun ayrıntıları"
            base.featureMessageLabel = "Özelliğin ayrıntıları"
        case .ru:
            base.cancel = "Отмена"
            base.subjectLabel = "Тема"
            base.bugSubjectPlaceholder = "Краткое описание ошибки"
            base.featureSubjectPlaceholder = "Краткое описание идеи"
            base.bugMessageLabel = "Подробности ошибки"
            base.featureMessageLabel = "Подробности идеи"
        case .es:
            base.cancel = "Cancelar"
            base.subjectLabel = "Asunto"
            base.bugSubjectPlaceholder = "Resumen breve del error"
            base.featureSubjectPlaceholder = "Resumen breve de la función"
            base.bugMessageLabel = "Detalles del problema"
            base.featureMessageLabel = "Detalles de la función"
        case .sk:
            base.cancel = "Zrušiť"
            base.subjectLabel = "Predmet"
            base.bugSubjectPlaceholder = "Stručné zhrnutie chyby"
            base.featureSubjectPlaceholder = "Stručné zhrnutie funkcie"
            base.bugMessageLabel = "Podrobnosti chyby"
            base.featureMessageLabel = "Podrobnosti funkcie"
        case .de:
            base.cancel = "Abbrechen"
            base.subjectLabel = "Betreff"
            base.bugSubjectPlaceholder = "Kurze Zusammenfassung des Fehlers"
            base.featureSubjectPlaceholder = "Kurze Zusammenfassung der Idee"
            base.bugMessageLabel = "Details zum Fehler"
            base.featureMessageLabel = "Details zur Idee"
        case .fr:
            base.cancel = "Annuler"
            base.subjectLabel = "Objet"
            base.bugSubjectPlaceholder = "Bref résumé du problème"
            base.featureSubjectPlaceholder = "Bref résumé de la fonctionnalité"
            base.bugMessageLabel = "Détails du problème"
            base.featureMessageLabel = "Détails de la fonctionnalité"
        case .it:
            base.cancel = "Annulla"
            base.subjectLabel = "Oggetto"
            base.bugSubjectPlaceholder = "Breve riassunto del problema"
            base.featureSubjectPlaceholder = "Breve riassunto della funzionalità"
            base.bugMessageLabel = "Dettagli del problema"
            base.featureMessageLabel = "Dettagli della funzionalità"
        case .ja:
            base.cancel = "キャンセル"
            base.subjectLabel = "件名"
            base.bugSubjectPlaceholder = "不具合の概要"
            base.featureSubjectPlaceholder = "機能の概要"
            base.bugMessageLabel = "問題の詳細"
            base.featureMessageLabel = "機能の詳細"
        case .ko:
            base.cancel = "취소"
            base.subjectLabel = "제목"
            base.bugSubjectPlaceholder = "버그 요약"
            base.featureSubjectPlaceholder = "기능 요약"
            base.bugMessageLabel = "문제 상세 내용"
            base.featureMessageLabel = "기능 상세 내용"
        case .zhHans:
            base.cancel = "取消"
            base.subjectLabel = "主题"
            base.bugSubjectPlaceholder = "简要描述问题"
            base.featureSubjectPlaceholder = "简要描述功能建议"
            base.bugMessageLabel = "问题详情"
            base.featureMessageLabel = "功能建议详情"
        case .zhTW:
            base.cancel = "取消"
            base.subjectLabel = "主旨"
            base.bugSubjectPlaceholder = "簡要描述問題"
            base.featureSubjectPlaceholder = "簡要描述功能建議"
            base.bugMessageLabel = "問題詳細資訊"
            base.featureMessageLabel = "功能建議詳細資訊"
        case .zhHK:
            base.cancel = "取消"
            base.subjectLabel = "主旨"
            base.bugSubjectPlaceholder = "簡要描述問題"
            base.featureSubjectPlaceholder = "簡要描述功能建議"
            base.bugMessageLabel = "問題詳細資料"
            base.featureMessageLabel = "功能建議詳細資料"
        case .uk:
            base.cancel = "Скасувати"
            base.subjectLabel = "Тема"
            base.bugSubjectPlaceholder = "Короткий опис помилки"
            base.featureSubjectPlaceholder = "Короткий опис пропозиції"
            base.bugMessageLabel = "Подробиці помилки"
            base.featureMessageLabel = "Подробиці пропозиції"
        }
        return base
    }
}

extension FeedbackStrings {
    static let enUS = FeedbackStrings(
        sectionTitle: "Feedback",
        openButton: "Send feedback",
        windowTitle: "Send feedback",
        bugTitle: "Bug",
        featureTitle: "Feature idea",
        bugPlaceholder: "Tell me what happened and what you expected.",
        featurePlaceholder: "Describe the idea and how it would help.",
        charactersFormat: "%d of 2000 characters",
        includeDiagnostics: "Include technical details",
        includeDiagnosticsCaption: "Adds only the technical details shown below. It does not include logs.",
        privacyNote: "No name, account, email, device identifier, logs, screenshots, files or clipboard content are included. Your public IP is temporarily processed for abuse protection and is not attached to the feedback.",
        sending: "Sending…",
        done: "Done",
        commandBug: "Report a bug",
        commandFeature: "Suggest a feature",
        commandSubtitle: "Send feedback"
    )

    static let ptBR = FeedbackStrings(
        sectionTitle: "Feedback",
        openButton: "Enviar feedback",
        windowTitle: "Enviar feedback",
        bugTitle: "Bug",
        featureTitle: "Ideia de recurso",
        bugPlaceholder: "Conte o que aconteceu e o que você esperava.",
        featurePlaceholder: "Descreva a ideia e como ela ajudaria.",
        charactersFormat: "%d de 2000 caracteres",
        includeDiagnostics: "Incluir dados técnicos",
        includeDiagnosticsCaption: "Adiciona somente os dados técnicos mostrados abaixo. Não inclui logs.",
        privacyNote: "Não são incluídos nome, conta, e-mail, identificador do aparelho, logs, capturas, arquivos ou conteúdo da área de transferência. Seu IP público é processado temporariamente contra abuso e não é anexado ao feedback.",
        sending: "Enviando…",
        done: "Concluído",
        commandBug: "Relatar um bug",
        commandFeature: "Sugerir um recurso",
        commandSubtitle: "Enviar feedback"
    )

    static let tr = FeedbackStrings(
        sectionTitle: "Geri bildirim",
        openButton: "Geri bildirim gönder",
        windowTitle: "Geri bildirim gönder",
        bugTitle: "Hata",
        featureTitle: "Özellik fikri",
        bugPlaceholder: "Ne olduğunu ve ne beklediğinizi anlatın.",
        featurePlaceholder: "Fikri ve nasıl yardımcı olacağını açıklayın.",
        charactersFormat: "2000 karakterden %d",
        includeDiagnostics: "Teknik ayrıntıları ekle",
        includeDiagnosticsCaption: "Yalnızca aşağıda gösterilen teknik ayrıntıları ekler. Günlükler eklenmez.",
        privacyNote: "Ad, hesap, e-posta, aygıt kimliği, günlük, ekran görüntüsü, dosya veya pano içeriği eklenmez. Genel IP adresiniz kötüye kullanımı önlemek için geçici olarak işlenir ve geri bildirime eklenmez.",
        sending: "Gönderiliyor…",
        done: "Bitti",
        commandBug: "Hata bildir",
        commandFeature: "Özellik öner",
        commandSubtitle: "Geri bildirim gönder"
    )

    static let ru = FeedbackStrings(
        sectionTitle: "Обратная связь",
        openButton: "Отправить отзыв",
        windowTitle: "Отправить отзыв",
        bugTitle: "Ошибка",
        featureTitle: "Идея функции",
        bugPlaceholder: "Опишите, что произошло и чего вы ожидали.",
        featurePlaceholder: "Опишите идею и чем она поможет.",
        charactersFormat: "%d из 2000 символов",
        includeDiagnostics: "Добавить технические данные",
        includeDiagnosticsCaption: "Добавляет только технические данные, показанные ниже. Журналы не добавляются.",
        privacyNote: "Имя, учётная запись, почта, идентификатор устройства, журналы, снимки, файлы и буфер обмена не добавляются. Публичный IP временно обрабатывается для защиты от злоупотреблений и не прикрепляется к отзыву.",
        sending: "Отправка…",
        done: "Готово",
        commandBug: "Сообщить об ошибке",
        commandFeature: "Предложить функцию",
        commandSubtitle: "Отправить отзыв"
    )

    static let es = FeedbackStrings(
        sectionTitle: "Comentarios",
        openButton: "Enviar comentarios",
        windowTitle: "Enviar comentarios",
        bugTitle: "Error",
        featureTitle: "Idea de función",
        bugPlaceholder: "Cuenta qué ocurrió y qué esperabas.",
        featurePlaceholder: "Describe la idea y cómo ayudaría.",
        charactersFormat: "%d de 2000 caracteres",
        includeDiagnostics: "Incluir datos técnicos",
        includeDiagnosticsCaption: "Añade solo los datos técnicos mostrados abajo. No incluye registros.",
        privacyNote: "No se incluyen nombre, cuenta, correo, identificador del dispositivo, registros, capturas, archivos ni portapapeles. Tu IP pública se procesa temporalmente contra abusos y no se adjunta al comentario.",
        sending: "Enviando…",
        done: "Listo",
        commandBug: "Informar de un error",
        commandFeature: "Sugerir una función",
        commandSubtitle: "Enviar comentarios"
    )

    static let sk = FeedbackStrings(
        sectionTitle: "Spätná väzba",
        openButton: "Poslať spätnú väzbu",
        windowTitle: "Poslať spätnú väzbu",
        bugTitle: "Chyba",
        featureTitle: "Nápad na funkciu",
        bugPlaceholder: "Napíšte, čo sa stalo a čo ste očakávali.",
        featurePlaceholder: "Opíšte nápad a ako by pomohol.",
        charactersFormat: "%d z 2000 znakov",
        includeDiagnostics: "Zahrnúť technické detaily",
        includeDiagnosticsCaption: "Pridá iba technické detaily zobrazené nižšie. Neobsahuje záznamy.",
        privacyNote: "Meno, účet, e-mail, identifikátor zariadenia, záznamy, snímky obrazovky, súbory ani obsah schránky sa neodosielajú. Vaša verejná IP adresa sa dočasne spracúva na ochranu pred zneužitím a k spätnej väzbe sa nepripája.",
        sending: "Odosiela sa…",
        done: "Hotovo",
        commandBug: "Nahlásiť chybu",
        commandFeature: "Navrhnúť funkciu",
        commandSubtitle: "Poslať spätnú väzbu"
    )

    static let de = FeedbackStrings(
        sectionTitle: "Feedback",
        openButton: "Feedback senden",
        windowTitle: "Feedback senden",
        bugTitle: "Fehler",
        featureTitle: "Funktionsidee",
        bugPlaceholder: "Beschreibe, was passiert ist und was du erwartet hast.",
        featurePlaceholder: "Beschreibe die Idee und wie sie helfen würde.",
        charactersFormat: "%d von 2000 Zeichen",
        includeDiagnostics: "Technische Daten mitsenden",
        includeDiagnosticsCaption: "Fügt nur die unten gezeigten technischen Daten hinzu. Keine Protokolle.",
        privacyNote: "Name, Konto, E-Mail, Gerätekennung, Protokolle, Bildschirmfotos, Dateien und Zwischenablage werden nicht mitgesendet. Die öffentliche IP wird kurzzeitig gegen Missbrauch verarbeitet und nicht ans Feedback angehängt.",
        sending: "Wird gesendet…",
        done: "Fertig",
        commandBug: "Fehler melden",
        commandFeature: "Funktion vorschlagen",
        commandSubtitle: "Feedback senden"
    )

    static let fr = FeedbackStrings(
        sectionTitle: "Avis",
        openButton: "Envoyer un avis",
        windowTitle: "Envoyer un avis",
        bugTitle: "Bug",
        featureTitle: "Idée de fonction",
        bugPlaceholder: "Décrivez ce qui s’est passé et ce que vous attendiez.",
        featurePlaceholder: "Décrivez l’idée et son utilité.",
        charactersFormat: "%d caractères sur 2000",
        includeDiagnostics: "Inclure les données techniques",
        includeDiagnosticsCaption: "Ajoute uniquement les données techniques affichées ci-dessous. Aucun journal.",
        privacyNote: "Aucun nom, compte, e-mail, identifiant d’appareil, journal, capture, fichier ou presse-papiers n’est inclus. Votre IP publique est traitée temporairement contre les abus et n’est pas jointe à l’avis.",
        sending: "Envoi…",
        done: "Terminé",
        commandBug: "Signaler un bug",
        commandFeature: "Suggérer une fonction",
        commandSubtitle: "Envoyer un avis"
    )

    static let it = FeedbackStrings(
        sectionTitle: "Feedback",
        openButton: "Invia feedback",
        windowTitle: "Invia feedback",
        bugTitle: "Bug",
        featureTitle: "Idea per una funzione",
        bugPlaceholder: "Descrivi cosa è successo e cosa ti aspettavi.",
        featurePlaceholder: "Descrivi l’idea e come potrebbe aiutare.",
        charactersFormat: "%d di 2000 caratteri",
        includeDiagnostics: "Includi dati tecnici",
        includeDiagnosticsCaption: "Aggiunge solo i dati tecnici mostrati sotto. Non include registri.",
        privacyNote: "Non vengono inclusi nome, account, e-mail, identificatore del dispositivo, registri, schermate, file o appunti. L’IP pubblico viene elaborato temporaneamente contro gli abusi e non è allegato al feedback.",
        sending: "Invio…",
        done: "Fine",
        commandBug: "Segnala un bug",
        commandFeature: "Suggerisci una funzione",
        commandSubtitle: "Invia feedback"
    )

    static let ja = FeedbackStrings(
        sectionTitle: "フィードバック",
        openButton: "フィードバックを送信",
        windowTitle: "フィードバックを送信",
        bugTitle: "不具合",
        featureTitle: "機能のアイデア",
        bugPlaceholder: "何が起き、どうなることを期待していたかを説明してください。",
        featurePlaceholder: "アイデアと、どのように役立つかを説明してください。",
        charactersFormat: "2000文字中%d文字",
        includeDiagnostics: "技術情報を含める",
        includeDiagnosticsCaption: "下に表示される技術情報だけを追加します。ログは含みません。",
        privacyNote: "名前、アカウント、メール、端末識別子、ログ、画像、ファイル、クリップボードは含まれません。公開 IP は不正利用対策のため一時的に処理され、フィードバックには添付されません。",
        sending: "送信中…",
        done: "完了",
        commandBug: "不具合を報告",
        commandFeature: "機能を提案",
        commandSubtitle: "フィードバックを送信"
    )

    static let ko = FeedbackStrings(
        sectionTitle: "피드백",
        openButton: "피드백 보내기",
        windowTitle: "피드백 보내기",
        bugTitle: "버그",
        featureTitle: "기능 아이디어",
        bugPlaceholder: "무슨 일이 있었고 무엇을 기대했는지 알려 주세요.",
        featurePlaceholder: "아이디어와 도움이 되는 이유를 설명해 주세요.",
        charactersFormat: "2000자 중 %d자",
        includeDiagnostics: "기술 정보 포함",
        includeDiagnosticsCaption: "아래에 표시된 기술 정보만 추가합니다. 로그는 포함하지 않습니다.",
        privacyNote: "이름, 계정, 이메일, 기기 식별자, 로그, 스크린샷, 파일, 클립보드 내용은 포함되지 않습니다. 공개 IP는 악용 방지를 위해 잠시 처리되며 피드백에 첨부되지 않습니다.",
        sending: "보내는 중…",
        done: "완료",
        commandBug: "버그 신고",
        commandFeature: "기능 제안",
        commandSubtitle: "피드백 보내기"
    )

    static let zhHans = FeedbackStrings(
        sectionTitle: "反馈",
        openButton: "发送反馈",
        windowTitle: "发送反馈",
        bugTitle: "错误",
        featureTitle: "功能建议",
        bugPlaceholder: "说明发生了什么以及你原本的预期。",
        featurePlaceholder: "说明你的想法以及它能带来什么帮助。",
        charactersFormat: "已输入 %d/2000 个字符",
        includeDiagnostics: "包含技术信息",
        includeDiagnosticsCaption: "仅添加下方显示的技术信息。不包含日志。",
        privacyNote: "不会包含姓名、账户、邮箱、设备标识符、日志、截图、文件或剪贴板内容。公共 IP 仅为防止滥用而临时处理，不会附加到反馈。",
        sending: "正在发送…",
        done: "完成",
        commandBug: "报告错误",
        commandFeature: "建议功能",
        commandSubtitle: "发送反馈"
    )

    static let zhTW = FeedbackStrings(
        sectionTitle: "意見回饋",
        openButton: "傳送意見",
        windowTitle: "傳送意見",
        bugTitle: "錯誤",
        featureTitle: "功能建議",
        bugPlaceholder: "說明發生了什麼以及你原本的預期。",
        featurePlaceholder: "說明你的想法以及它能帶來什麼幫助。",
        charactersFormat: "已輸入 %d/2000 個字元",
        includeDiagnostics: "包含技術資訊",
        includeDiagnosticsCaption: "只加入下方顯示的技術資料。不包含記錄。",
        privacyNote: "不會包含姓名、帳號、電郵、裝置識別碼、記錄、截圖、檔案或剪貼簿內容。公開 IP 只為防止濫用而暫時處理，不會附加到意見。",
        sending: "正在傳送…",
        done: "完成",
        commandBug: "回報錯誤",
        commandFeature: "建議功能",
        commandSubtitle: "傳送意見"
    )

    static let zhHK = FeedbackStrings(
        sectionTitle: "意見回饋",
        openButton: "傳送意見",
        windowTitle: "傳送意見",
        bugTitle: "錯誤",
        featureTitle: "功能建議",
        bugPlaceholder: "說明發生了甚麼以及你原本的預期。",
        featurePlaceholder: "說明你的想法以及它能帶來甚麼幫助。",
        charactersFormat: "已輸入 %d/2000 個字元",
        includeDiagnostics: "包含技術資料",
        includeDiagnosticsCaption: "只加入下方顯示的技術資料。不包含記錄。",
        privacyNote: "不會包含姓名、帳戶、電郵、裝置識別碼、記錄、截圖、檔案或剪貼簿內容。公開 IP 只為防止濫用而暫時處理，不會附加到意見。",
        sending: "正在傳送…",
        done: "完成",
        commandBug: "報告錯誤",
        commandFeature: "建議功能",
        commandSubtitle: "傳送意見"
    )
    static let uk = FeedbackStrings(
        sectionTitle: "Відгук",
        openButton: "Надіслати відгук",
        windowTitle: "Надіслати відгук",
        bugTitle: "Помилка",
        featureTitle: "Ідея функції",
        bugPlaceholder: "Розкажіть, що сталося та що ви очікували.",
        featurePlaceholder: "Опишіть ідею та як вона допоможе.",
        charactersFormat: "%d з 2000 символів",
        includeDiagnostics: "Включити технічні деталі",
        includeDiagnosticsCaption: "Додає лише технічні деталі, показані нижче. Вони не включають журнали.",
        privacyNote: "Не включає ім’я, обліковий запис, email, ідентифікатор пристрою, журнали, знімки екрана, файли чи вміст буфера обміну. Ваша публічна IP-адреса нетривало обробляється для захисту від зловживань і не прив’язується до відгуку.",
        sending: "Надсилання…",
        done: "Готово",
        commandBug: "Повідомити про помилку",
        commandFeature: "Запропонувати функцію",
        commandSubtitle: "Надіслати відгук"
    )
}
