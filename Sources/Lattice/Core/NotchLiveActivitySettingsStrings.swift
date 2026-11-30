// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchLiveActivitySettingsStrings {
    let openWithShortcut: String
    let showOn: String
    let dynamicIslandSize: String
    let useScrollGestures: String
    let turnOnHapticFeedback: String
    let showInScreenshots: String
    let onlyShowActivityWhenRoom: String
    let onlyShowActivityWhenRoomHint: String
    let showActivityInFullscreen: String
    let showActivityInFullscreenHint: String
    let showActivityOnLockScreen: String
}

extension FeatureStrings {
    static func notchLiveActivitySettings(_ language: AppLanguage) -> NotchLiveActivitySettingsStrings {
        switch language {
        case .enUS:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Open Dynamic Island with shortcut",
                showOn: "Show Dynamic Island on",
                dynamicIslandSize: "Dynamic Island Size",
                useScrollGestures: "Use Scroll Gestures",
                turnOnHapticFeedback: "Turn on Haptic feedback",
                showInScreenshots: "Show Dynamic Island in screenshots",
                onlyShowActivityWhenRoom: "Only show live activity when space allows",
                onlyShowActivityWhenRoomHint: "If there isn’t enough space in the menu bar, live activity is hidden.",
                showActivityInFullscreen: "Show live activity in full screen",
                showActivityInFullscreenHint: "Indicators still appear in full screen.",
                showActivityOnLockScreen: "Show live activity on lock screen")
        case .ptBR:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Abrir a Ilha Dinâmica com atalho",
                showOn: "Mostrar a Ilha Dinâmica em",
                dynamicIslandSize: "Tamanho da Ilha Dinâmica",
                useScrollGestures: "Usar gestos de rolagem",
                turnOnHapticFeedback: "Ativar retorno tátil",
                showInScreenshots: "Mostrar a Ilha Dinâmica em capturas de tela",
                onlyShowActivityWhenRoom: "Mostrar atividade ao vivo apenas quando o espaço permitir",
                onlyShowActivityWhenRoomHint: "Se não houver espaço suficiente na barra de menus, a atividade ao vivo será ocultada.",
                showActivityInFullscreen: "Mostrar atividade ao vivo em tela cheia",
                showActivityInFullscreenHint: "Os indicadores continuam aparecendo em tela cheia.",
                showActivityOnLockScreen: "Mostrar atividade ao vivo na tela bloqueada")
        case .es:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Abrir Isla Dinámica con atajo",
                showOn: "Mostrar Isla Dinámica en",
                dynamicIslandSize: "Tamaño de Isla Dinámica",
                useScrollGestures: "Usar gestos de desplazamiento",
                turnOnHapticFeedback: "Activar vibración táctil",
                showInScreenshots: "Mostrar Isla Dinámica en capturas de pantalla",
                onlyShowActivityWhenRoom: "Mostrar actividad en vivo solo cuando el espacio lo permita",
                onlyShowActivityWhenRoomHint: "Si no hay suficiente espacio en la barra de menús, la actividad en vivo se ocultará.",
                showActivityInFullscreen: "Mostrar actividad en vivo en pantalla completa",
                showActivityInFullscreenHint: "Los indicadores siguen apareciendo en pantalla completa.",
                showActivityOnLockScreen: "Mostrar actividad en vivo en la pantalla de bloqueo")
        case .sk:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Otvoriť Dynamický ostrov skratkou",
                showOn: "Zobraziť Dynamický ostrov na",
                dynamicIslandSize: "Veľkosť Dynamický ostrov",
                useScrollGestures: "Používať gestá posúvania",
                turnOnHapticFeedback: "Zapnúť haptickú odozvu",
                showInScreenshots: "Zobraziť Dynamický ostrov na snímkach obrazovky",
                onlyShowActivityWhenRoom: "Zobrazovať živú aktivitu, len ak to priestor dovoľuje",
                onlyShowActivityWhenRoomHint: "Ak v lište nie je dostatok miesta, živá aktivita sa skryje.",
                showActivityInFullscreen: "Zobraziť živú aktivitu na celej obrazovke",
                showActivityInFullscreenHint: "Indikátory sa na celej obrazovke zobrazujú aj naďalej.",
                showActivityOnLockScreen: "Zobraziť živú aktivitu na zamknutej obrazovke")
        case .de:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Dynamic Island mit Kurzbefehl öffnen",
                showOn: "Dynamic Island anzeigen auf",
                dynamicIslandSize: "Dynamic Island-Größe",
                useScrollGestures: "Scrollgesten verwenden",
                turnOnHapticFeedback: "Haptisches Feedback aktivieren",
                showInScreenshots: "Dynamic Island in Screenshots anzeigen",
                onlyShowActivityWhenRoom: "Live-Aktivitäten nur bei ausreichendem Platz anzeigen",
                onlyShowActivityWhenRoomHint: "Wenn in der Menüleiste nicht genügend Platz ist, wird die Live-Aktivität ausgeblendet.",
                showActivityInFullscreen: "Live-Aktivität im Vollbildmodus anzeigen",
                showActivityInFullscreenHint: "Indikatoren erscheinen auch im Vollbildmodus.",
                showActivityOnLockScreen: "Live-Aktivität auf dem Sperrbildschirm anzeigen")
        case .fr:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Ouvrir le Dynamic Island avec un raccourci",
                showOn: "Afficher le Dynamic Island sur",
                dynamicIslandSize: "Taille de Dynamic Island",
                useScrollGestures: "Utiliser les gestes de défilement",
                turnOnHapticFeedback: "Activer le retour haptique",
                showInScreenshots: "Afficher le Dynamic Island dans les captures d’écran",
                onlyShowActivityWhenRoom: "Afficher l’activité en direct uniquement si l’espace le permet",
                onlyShowActivityWhenRoomHint: "S’il n’y a pas assez d’espace dans la barre des menus, l’activité en direct est masquée.",
                showActivityInFullscreen: "Afficher l’activité en direct en plein écran",
                showActivityInFullscreenHint: "Les indicateurs restent affichés en plein écran.",
                showActivityOnLockScreen: "Afficher l’activité en direct sur l’écran verrouillé")
        case .it:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Apri Dynamic Island con abbreviazione",
                showOn: "Mostra Dynamic Island su",
                dynamicIslandSize: "Dimensioni Dynamic Island",
                useScrollGestures: "Usa gesti di scorrimento",
                turnOnHapticFeedback: "Attiva feedback aptico",
                showInScreenshots: "Mostra Dynamic Island nelle istantanee dello schermo",
                onlyShowActivityWhenRoom: "Mostra attività dal vivo solo se lo spazio lo consente",
                onlyShowActivityWhenRoomHint: "Se non c’è abbastanza spazio nella barra dei menu, l’attività dal vivo viene nascosta.",
                showActivityInFullscreen: "Mostra attività dal vivo a schermo intero",
                showActivityInFullscreenHint: "Gli indicatori restano visibili a schermo intero.",
                showActivityOnLockScreen: "Mostra attività dal vivo sulla schermata di blocco")
        case .ru:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Открыть Динамический остров сочетанием клавиш",
                showOn: "Показывать Динамический остров на",
                dynamicIslandSize: "Размер Динамический остров",
                useScrollGestures: "Использовать жесты прокрутки",
                turnOnHapticFeedback: "Включить тактильный отклик",
                showInScreenshots: "Показывать Динамический остров на снимках экрана",
                onlyShowActivityWhenRoom: "Показывать эфир активности, только если позволяет место",
                onlyShowActivityWhenRoomHint: "Если в строке меню недостаточно места, эфир активности будет скрыт.",
                showActivityInFullscreen: "Показывать эфир активности в полноэкранном режиме",
                showActivityInFullscreenHint: "Индикаторы по-прежнему видны в полноэкранном режиме.",
                showActivityOnLockScreen: "Показывать эфир активности на экране блокировки")
        case .tr:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Dinamik Ada’yı kestirmeyle aç",
                showOn: "Dinamik Ada’yı şurada göster:",
                dynamicIslandSize: "Dinamik Ada Boyutu",
                useScrollGestures: "Kaydırma hareketlerini kullan",
                turnOnHapticFeedback: "Dokunsal geri bildirimi aç",
                showInScreenshots: "Dinamik Ada’yı ekran görüntülerinde göster",
                onlyShowActivityWhenRoom: "Canlı etkinliği yalnızca alan izin verdiğinde göster",
                onlyShowActivityWhenRoomHint: "Menü çubuğunda yeterli alan yoksa canlı etkinlik gizlenir.",
                showActivityInFullscreen: "Tam ekranda canlı etkinliği göster",
                showActivityInFullscreenHint: "Göstergeler tam ekranda da görünür.",
                showActivityOnLockScreen: "Canlı etkinliği kilit ekranında göster")
        case .ja:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "ショートカットでDynamic Islandを開く",
                showOn: "Dynamic Islandを表示する画面",
                dynamicIslandSize: "Dynamic Islandのサイズ",
                useScrollGestures: "スクロールジェスチャを使用",
                turnOnHapticFeedback: "触覚フィードバックを有効にする",
                showInScreenshots: "スクリーンショットにDynamic Islandを表示",
                onlyShowActivityWhenRoom: "スペースに余裕がある場合のみライブアクティビティを表示",
                onlyShowActivityWhenRoomHint: "メニューバーに十分なスペースがない場合、ライブアクティビティは非表示になります。",
                showActivityInFullscreen: "フルスクリーン時にライブアクティビティを表示",
                showActivityInFullscreenHint: "インジケータはフルスクリーン時も表示されます。",
                showActivityOnLockScreen: "ロック画面にライブアクティビティを表示")
        case .ko:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "단축키로 Dynamic Island 열기",
                showOn: "Dynamic Island 표시 화면",
                dynamicIslandSize: "Dynamic Island 크기",
                useScrollGestures: "스크롤 제스처 사용",
                turnOnHapticFeedback: "햅틱 피드백 켜기",
                showInScreenshots: "스크린샷에 Dynamic Island 표시",
                onlyShowActivityWhenRoom: "공간이 허용될 때만 실시간 활동 표시",
                onlyShowActivityWhenRoomHint: "메뉴 막대에 공간이 충분하지 않으면 실시간 활동이 숨겨집니다.",
                showActivityInFullscreen: "전체 화면에서 실시간 활동 표시",
                showActivityInFullscreenHint: "표시기는 전체 화면에서도 나타납니다.",
                showActivityOnLockScreen: "잠금 화면에 실시간 활동 표시")
        case .zhHans:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "使用快捷键打开灵动岛",
                showOn: "在以下屏幕显示灵动岛",
                dynamicIslandSize: "灵动岛大小",
                useScrollGestures: "使用滚动手势",
                turnOnHapticFeedback: "开启触感反馈",
                showInScreenshots: "在屏幕截图中显示灵动岛",
                onlyShowActivityWhenRoom: "仅在空间允许时显示实时活动",
                onlyShowActivityWhenRoomHint: "如果菜单栏空间不足，实时活动将被隐藏。",
                showActivityInFullscreen: "全屏时显示实时活动",
                showActivityInFullscreenHint: "指示器在全屏时仍会显示。",
                showActivityOnLockScreen: "在锁定屏幕上显示实时活动")
        case .zhTW:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "使用快捷鍵開啟動態島",
                showOn: "在以下螢幕顯示動態島",
                dynamicIslandSize: "動態島大小",
                useScrollGestures: "使用捲動手勢",
                turnOnHapticFeedback: "開啟觸覺回饋",
                showInScreenshots: "在螢幕截圖中顯示動態島",
                onlyShowActivityWhenRoom: "僅在空間允許時顯示即時動態",
                onlyShowActivityWhenRoomHint: "若選單列空間不足，即時動態將會隱藏。",
                showActivityInFullscreen: "全螢幕時顯示即時動態",
                showActivityInFullscreenHint: "指示器在全螢幕時仍會顯示。",
                showActivityOnLockScreen: "在鎖定畫面上顯示即時動態")
        case .zhHK:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "使用快捷鍵開啟動態島",
                showOn: "在以下螢幕顯示動態島",
                dynamicIslandSize: "動態島大小",
                useScrollGestures: "使用捲動手勢",
                turnOnHapticFeedback: "開啟觸覺回饋",
                showInScreenshots: "在螢幕截圖中顯示動態島",
                onlyShowActivityWhenRoom: "僅在空間允許時顯示即時動態",
                onlyShowActivityWhenRoomHint: "若選單列空間不足，即時動態將會隱藏。",
                showActivityInFullscreen: "全螢幕時顯示即時動態",
                showActivityInFullscreenHint: "指示器在全螢幕時仍會顯示。",
                showActivityOnLockScreen: "在鎖定畫面上顯示即時動態")
        case .uk:
            return NotchLiveActivitySettingsStrings(
                openWithShortcut: "Відкрити Динамічний острів комбінацією клавіш",
                showOn: "Показувати Динамічний острів на",
                dynamicIslandSize: "Розмір Динамічний острів",
                useScrollGestures: "Використовувати жести прокручування",
                turnOnHapticFeedback: "Увімкнути тактильний відгук",
                showInScreenshots: "Показувати Динамічний острів на знімках екрана",
                onlyShowActivityWhenRoom: "Показувати інтерактивні трансляції, лише якщо дозволяє місце",
                onlyShowActivityWhenRoomHint: "Якщо в рядку меню недостатньо місця, інтерактивні трансляції будуть приховані.",
                showActivityInFullscreen: "Показувати інтерактивні трансляції на весь екран",
                showActivityInFullscreenHint: "Індикатори й надалі видно на весь екран.",
                showActivityOnLockScreen: "Показувати інтерактивні трансляції на замкненому екрані")
        }
    }
}
