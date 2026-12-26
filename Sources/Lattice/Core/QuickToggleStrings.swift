// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Strings for the quick toggles tab. Same contract as the other
/// FeatureStrings structs: memberwise init in declaration order, one static
/// per language, all in this file.
struct QuickToggleFeatureStrings {
    let pageTitle: String
    let darkModeToDark: String
    let darkModeToLight: String
    let emptyTrashTitle: String
    let emptyTrashConfirmTitle: String
    let emptyTrashConfirmMessage: String
    let emptyTrashConfirmButton: String
    let ejectTitle: String
    let hiddenFilesShow: String
    let hiddenFilesHide: String
    let desktopIconsHide: String
    let desktopIconsShow: String
    let lockScreenTitle: String
    let displayOffTitle: String
    let screenSaverTitle: String
    let quitAllTitle: String
    let quitOthersTitle: String
    let actionFailed: String
}

extension FeatureStrings {
    static func quickToggles(_ language: AppLanguage) -> QuickToggleFeatureStrings {
        switch language {
        case .enUS: return .enUS
        case .ptBR: return .ptBR
        case .tr: return .tr
        case .ru: return .ru
        case .es: return .es
        case .sk: return .sk
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ja: return .ja
        case .ko: return .ko
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }
}

extension QuickToggleFeatureStrings {
    static let enUS = QuickToggleFeatureStrings(
        pageTitle: "Quick Controls",
        darkModeToDark: "Switch to Dark Mode",
        darkModeToLight: "Switch to Light Mode",
        emptyTrashTitle: "Empty Trash",
        emptyTrashConfirmTitle: "Empty Trash?",
        emptyTrashConfirmMessage: "Trash will be cleared. This action cannot be undone.",
        emptyTrashConfirmButton: "Empty Trash",
        ejectTitle: "Eject All Disks",
        hiddenFilesShow: "Show Hidden Files",
        hiddenFilesHide: "Hide Hidden Files",
        desktopIconsHide: "Hide Desktop Icons",
        desktopIconsShow: "Show Desktop Icons",
        lockScreenTitle: "Lock Screen",
        displayOffTitle: "Turn Display Off",
        screenSaverTitle: "Start Screensaver",
        quitAllTitle: "Quit All Apps",
        quitOthersTitle: "Quit All Apps Except Front",
        actionFailed: "Could not complete."
    )

    static let ptBR = QuickToggleFeatureStrings(
        pageTitle: "Controles rápidos",
        darkModeToDark: "Ativar o modo escuro",
        darkModeToLight: "Ativar o modo claro",
        emptyTrashTitle: "Esvaziar Lixeira",
        emptyTrashConfirmTitle: "Esvaziar Lixeira?",
        emptyTrashConfirmMessage: "A Lixeira será esvaziada. Esta ação não pode ser desfeita.",
        emptyTrashConfirmButton: "Esvaziar Lixeira",
        ejectTitle: "Ejetar todos os discos",
        hiddenFilesShow: "Mostrar arquivos ocultos",
        hiddenFilesHide: "Ocultar arquivos ocultos",
        desktopIconsHide: "Ocultar ícones da mesa",
        desktopIconsShow: "Mostrar ícones da mesa",
        lockScreenTitle: "Bloquear Tela",
        displayOffTitle: "Desligar Tela",
        screenSaverTitle: "Iniciar Protetor de Tela",
        quitAllTitle: "Encerrar todos os apps",
        quitOthersTitle: "Encerrar todos os apps exceto o da frente",
        actionFailed: "Não foi possível concluir."
    )

    static let tr = QuickToggleFeatureStrings(
        pageTitle: "Hızlı Denetimler",
        darkModeToDark: "Karanlık moda geç",
        darkModeToLight: "Açık moda geç",
        emptyTrashTitle: "Çöp Sepeti’ni Boşalt",
        emptyTrashConfirmTitle: "Çöp Sepeti Boşaltılsın mı?",
        emptyTrashConfirmMessage: "Çöp Sepeti boşaltılacak. Bu işlem geri alınamaz.",
        emptyTrashConfirmButton: "Çöp Sepeti’ni Boşalt",
        ejectTitle: "Tüm diskleri çıkar",
        hiddenFilesShow: "Gizli dosyaları göster",
        hiddenFilesHide: "Gizli dosyaları gizle",
        desktopIconsHide: "Masaüstü simgelerini gizle",
        desktopIconsShow: "Masaüstü simgelerini göster",
        lockScreenTitle: "Ekranı Kilitle",
        displayOffTitle: "Ekranı Kapat",
        screenSaverTitle: "Ekran Koruyucuyu Başlat",
        quitAllTitle: "Tüm uygulamaları kapat",
        quitOthersTitle: "Öndeki dışında tüm uygulamaları kapat",
        actionFailed: "Tamamlanamadı."
    )

    static let ru = QuickToggleFeatureStrings(
        pageTitle: "Быстрые элементы управления",
        darkModeToDark: "Включить тёмный режим",
        darkModeToLight: "Включить светлый режим",
        emptyTrashTitle: "Очистить Корзину",
        emptyTrashConfirmTitle: "Очистить Корзину?",
        emptyTrashConfirmMessage: "Корзина будет очищена. Это действие нельзя отменить.",
        emptyTrashConfirmButton: "Очистить Корзину",
        ejectTitle: "Извлечь все диски",
        hiddenFilesShow: "Показать скрытые файлы",
        hiddenFilesHide: "Скрыть скрытые файлы",
        desktopIconsHide: "Скрыть значки рабочего стола",
        desktopIconsShow: "Показать значки рабочего стола",
        lockScreenTitle: "Заблокировать экран",
        displayOffTitle: "Выключить экран",
        screenSaverTitle: "Запустить заставку",
        quitAllTitle: "Закрыть все приложения",
        quitOthersTitle: "Закрыть все приложения, кроме активного",
        actionFailed: "Не удалось выполнить."
    )

    static let es = QuickToggleFeatureStrings(
        pageTitle: "Controles rápidos",
        darkModeToDark: "Cambiar al modo oscuro",
        darkModeToLight: "Cambiar al modo claro",
        emptyTrashTitle: "Vaciar Papelera",
        emptyTrashConfirmTitle: "¿Vaciar Papelera?",
        emptyTrashConfirmMessage: "Se vaciará la Papelera. Esta acción no se puede deshacer.",
        emptyTrashConfirmButton: "Vaciar Papelera",
        ejectTitle: "Expulsar todos los discos",
        hiddenFilesShow: "Mostrar archivos ocultos",
        hiddenFilesHide: "Ocultar archivos ocultos",
        desktopIconsHide: "Ocultar iconos del escritorio",
        desktopIconsShow: "Mostrar iconos del escritorio",
        lockScreenTitle: "Bloquear pantalla",
        displayOffTitle: "Apagar pantalla",
        screenSaverTitle: "Iniciar salvapantallas",
        quitAllTitle: "Salir de todas las apps",
        quitOthersTitle: "Salir de todas las apps excepto la del frente",
        actionFailed: "No se pudo completar."
    )

    static let sk = QuickToggleFeatureStrings(
        pageTitle: "Rýchle ovládacie prvky",
        darkModeToDark: "Prepnúť na tmavý režim",
        darkModeToLight: "Prepnúť na svetlý režim",
        emptyTrashTitle: "Vyprázdniť Kôš",
        emptyTrashConfirmTitle: "Vyprázdniť Kôš?",
        emptyTrashConfirmMessage: "Kôš sa vyprázdni. Túto akciu nemožno vrátiť späť.",
        emptyTrashConfirmButton: "Vyprázdniť Kôš",
        ejectTitle: "Vysunúť všetky disky",
        hiddenFilesShow: "Zobraziť skryté súbory",
        hiddenFilesHide: "Skryť skryté súbory",
        desktopIconsHide: "Skryť ikony na ploche",
        desktopIconsShow: "Zobraziť ikony na ploche",
        lockScreenTitle: "Uzamknúť obrazovku",
        displayOffTitle: "Vypnúť displej",
        screenSaverTitle: "Spustiť šetrič obrazovky",
        quitAllTitle: "Ukončiť všetky aplikácie",
        quitOthersTitle: "Ukončiť všetky aplikácie okrem tej vpredu",
        actionFailed: "Nepodarilo sa dokončiť."
    )

    static let de = QuickToggleFeatureStrings(
        pageTitle: "Schnellsteuerungen",
        darkModeToDark: "Zum Dunkelmodus wechseln",
        darkModeToLight: "Zum Hellmodus wechseln",
        emptyTrashTitle: "Papierkorb entleeren",
        emptyTrashConfirmTitle: "Papierkorb entleeren?",
        emptyTrashConfirmMessage: "Der Papierkorb wird geleert. Dies kann nicht rückgängig gemacht werden.",
        emptyTrashConfirmButton: "Papierkorb entleeren",
        ejectTitle: "Alle Festplatten auswerfen",
        hiddenFilesShow: "Versteckte Dateien einblenden",
        hiddenFilesHide: "Versteckte Dateien ausblenden",
        desktopIconsHide: "Schreibtischsymbole ausblenden",
        desktopIconsShow: "Schreibtischsymbole einblenden",
        lockScreenTitle: "Bildschirm sperren",
        displayOffTitle: "Bildschirm ausschalten",
        screenSaverTitle: "Bildschirmschoner starten",
        quitAllTitle: "Alle Apps beenden",
        quitOthersTitle: "Alle Apps außer der vorderen beenden",
        actionFailed: "Konnte nicht abgeschlossen werden."
    )

    static let fr = QuickToggleFeatureStrings(
        pageTitle: "Commandes rapides",
        darkModeToDark: "Passer en mode sombre",
        darkModeToLight: "Passer en mode clair",
        emptyTrashTitle: "Vider la Corbeille",
        emptyTrashConfirmTitle: "Vider la Corbeille\u{00A0}?",
        emptyTrashConfirmMessage: "La Corbeille sera vidée. Cette action est irréversible.",
        emptyTrashConfirmButton: "Vider la Corbeille",
        ejectTitle: "Éjecter tous les disques",
        hiddenFilesShow: "Afficher les fichiers masqués",
        hiddenFilesHide: "Masquer les fichiers masqués",
        desktopIconsHide: "Masquer les icônes du bureau",
        desktopIconsShow: "Afficher les icônes du bureau",
        lockScreenTitle: "Verrouiller l’écran",
        displayOffTitle: "Éteindre l’écran",
        screenSaverTitle: "Lancer l’économiseur d’écran",
        quitAllTitle: "Quitter toutes les apps",
        quitOthersTitle: "Quitter toutes les apps sauf celle au premier plan",
        actionFailed: "Impossible de terminer."
    )

    static let it = QuickToggleFeatureStrings(
        pageTitle: "Controlli rapidi",
        darkModeToDark: "Passa alla modalità scura",
        darkModeToLight: "Passa alla modalità chiara",
        emptyTrashTitle: "Svuota Cestino",
        emptyTrashConfirmTitle: "Svuotare il Cestino?",
        emptyTrashConfirmMessage: "Il Cestino verrà svuotato. Questa azione non può essere annullata.",
        emptyTrashConfirmButton: "Svuota Cestino",
        ejectTitle: "Espelli tutti i dischi",
        hiddenFilesShow: "Mostra i file nascosti",
        hiddenFilesHide: "Nascondi i file nascosti",
        desktopIconsHide: "Nascondi le icone della scrivania",
        desktopIconsShow: "Mostra le icone della scrivania",
        lockScreenTitle: "Blocca schermo",
        displayOffTitle: "Spegni schermo",
        screenSaverTitle: "Avvia salvaschermo",
        quitAllTitle: "Esci da tutte le app",
        quitOthersTitle: "Esci da tutte le app tranne quella in primo piano",
        actionFailed: "Impossibile completare."
    )

    static let ja = QuickToggleFeatureStrings(
        pageTitle: "クイックコントロール",
        darkModeToDark: "ダークモードに切り替える",
        darkModeToLight: "ライトモードに切り替える",
        emptyTrashTitle: "ゴミ箱を空にする",
        emptyTrashConfirmTitle: "ゴミ箱を空にしますか?",
        emptyTrashConfirmMessage: "ゴミ箱を空にします。この操作は取り消せません。",
        emptyTrashConfirmButton: "ゴミ箱を空にする",
        ejectTitle: "すべてのディスクを取り出す",
        hiddenFilesShow: "不可視ファイルを表示",
        hiddenFilesHide: "不可視ファイルを隠す",
        desktopIconsHide: "デスクトップのアイコンを隠す",
        desktopIconsShow: "デスクトップのアイコンを表示",
        lockScreenTitle: "画面をロック",
        displayOffTitle: "ディスプレイをオフ",
        screenSaverTitle: "スクリーンセーバを開始",
        quitAllTitle: "すべてのアプリを終了",
        quitOthersTitle: "最前面以外のすべてのアプリを終了",
        actionFailed: "完了できませんでした。"
    )

    static let ko = QuickToggleFeatureStrings(
        pageTitle: "빠른 제어",
        darkModeToDark: "다크 모드로 전환",
        darkModeToLight: "라이트 모드로 전환",
        emptyTrashTitle: "휴지통 비우기",
        emptyTrashConfirmTitle: "휴지통을 비울까요?",
        emptyTrashConfirmMessage: "휴지통을 비웁니다. 이 작업은 취소할 수 없습니다.",
        emptyTrashConfirmButton: "휴지통 비우기",
        ejectTitle: "모든 디스크 추출",
        hiddenFilesShow: "숨겨진 파일 보기",
        hiddenFilesHide: "숨겨진 파일 가리기",
        desktopIconsHide: "데스크탑 아이콘 가리기",
        desktopIconsShow: "데스크탑 아이콘 보기",
        lockScreenTitle: "화면 잠금",
        displayOffTitle: "디스플레이 끄기",
        screenSaverTitle: "화면 보호기 시작",
        quitAllTitle: "모든 앱 종료",
        quitOthersTitle: "맨 앞의 앱을 제외하고 모든 앱 종료",
        actionFailed: "완료할 수 없습니다."
    )

    static let zhHans = QuickToggleFeatureStrings(
        pageTitle: "快捷控制",
        darkModeToDark: "切换到深色模式",
        darkModeToLight: "切换到浅色模式",
        emptyTrashTitle: "清倒废纸篓",
        emptyTrashConfirmTitle: "要清倒废纸篓吗？",
        emptyTrashConfirmMessage: "将清空废纸篓。此操作无法撤销。",
        emptyTrashConfirmButton: "清倒废纸篓",
        ejectTitle: "推出所有磁盘",
        hiddenFilesShow: "显示隐藏的文件",
        hiddenFilesHide: "不显示隐藏的文件",
        desktopIconsHide: "隐藏桌面图标",
        desktopIconsShow: "显示桌面图标",
        lockScreenTitle: "锁定屏幕",
        displayOffTitle: "关闭显示器",
        screenSaverTitle: "启动屏幕保护程序",
        quitAllTitle: "退出所有应用",
        quitOthersTitle: "退出最前面应用以外的所有应用",
        actionFailed: "无法完成。"
    )

    static let zhTW = QuickToggleFeatureStrings(
        pageTitle: "快捷控制",
        darkModeToDark: "切換到深色模式",
        darkModeToLight: "切換到淺色模式",
        emptyTrashTitle: "清空垃圾桶",
        emptyTrashConfirmTitle: "要清空垃圾桶嗎?",
        emptyTrashConfirmMessage: "將清空垃圾桶。此操作無法復原。",
        emptyTrashConfirmButton: "清空垃圾桶",
        ejectTitle: "退出所有磁碟",
        hiddenFilesShow: "顯示隱藏的檔案",
        hiddenFilesHide: "不顯示隱藏的檔案",
        desktopIconsHide: "隱藏桌面圖像",
        desktopIconsShow: "顯示桌面圖像",
        lockScreenTitle: "鎖定螢幕",
        displayOffTitle: "關閉顯示器",
        screenSaverTitle: "啟動螢幕保護程式",
        quitAllTitle: "結束所有應用程式",
        quitOthersTitle: "結束最前方應用程式以外的所有應用程式",
        actionFailed: "無法完成。"
    )

    static let zhHK = QuickToggleFeatureStrings(
        pageTitle: "快捷控制",
        darkModeToDark: "切換至深色模式",
        darkModeToLight: "切換至淺色模式",
        emptyTrashTitle: "清空垃圾桶",
        emptyTrashConfirmTitle: "要清空垃圾桶嗎?",
        emptyTrashConfirmMessage: "將清空垃圾桶。此操作無法復原。",
        emptyTrashConfirmButton: "清空垃圾桶",
        ejectTitle: "推出所有磁碟",
        hiddenFilesShow: "顯示隱藏的檔案",
        hiddenFilesHide: "不顯示隱藏的檔案",
        desktopIconsHide: "隱藏桌面圖像",
        desktopIconsShow: "顯示桌面圖像",
        lockScreenTitle: "鎖定螢幕",
        displayOffTitle: "關閉顯示器",
        screenSaverTitle: "啟動螢幕保護程式",
        quitAllTitle: "結束所有應用程式",
        quitOthersTitle: "結束最前方應用程式以外的所有應用程式",
        actionFailed: "無法完成。"
    )
    static let uk = QuickToggleFeatureStrings(
        pageTitle: "Швидкі елементи керування",
        darkModeToDark: "Перемикнути на темний режим",
        darkModeToLight: "Перемикнути на світлий режим",
        emptyTrashTitle: "Очистити Смітник",
        emptyTrashConfirmTitle: "Очистити Смітник?",
        emptyTrashConfirmMessage: "Смітник буде очищено. Цю дію не можна скасувати.",
        emptyTrashConfirmButton: "Очистити Смітник",
        ejectTitle: "Вийняти всі диски",
        hiddenFilesShow: "Показати приховані файли",
        hiddenFilesHide: "Сховати приховані файли",
        desktopIconsHide: "Сховати значки робочого стола",
        desktopIconsShow: "Показати значки робочого стола",
        lockScreenTitle: "Заблокувати екран",
        displayOffTitle: "Вимкнути дисплей",
        screenSaverTitle: "Запустити зберігач екрана",
        quitAllTitle: "Закрити всі програми",
        quitOthersTitle: "Закрити всі програми, крім активної",
        actionFailed: "Не вдалося завершити."
    )
}
