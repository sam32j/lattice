import Foundation

enum SettingsFollowupStrings {
    enum Key: Int {
        case showMenuIcon, accessoryBattery, bluetoothExplanation,
             openLatticeIn, openLatticeShortcut,
             latticeWillBeHiddenTitle, latticeWillBeHiddenMessage, hideLatticeButton,
             allTools, menuIconOpensWindow, islandUsesOpenLattice
    }

    static func text(_ key: Key, _ language: AppLanguage) -> String {
        let values: [String]
        switch language {
        case .enUS: values = ["Show menu bar icon", "Accessory battery",
            "Read battery levels for Bluetooth accessories. Everything stays on your Mac.",
            "Open Lattice in", "Open Lattice with shortcut",
            "Lattice Will Be Hidden", "Lattice will keep running in the background. You can still access your tools using keyboard shortcuts.", "Hide Lattice", "All Tools",
            "The menu bar icon always opens the floating window.", "Same shortcut as Open Lattice. Change it in General."]
        case .ptBR: values = ["Mostrar o ícone na barra de menus", "Bateria dos acessórios",
            "Lê a bateria dos acessórios Bluetooth. Tudo fica no seu Mac.",
            "Abrir o Lattice em", "Abrir o Lattice com atalho",
            "O Lattice será ocultado", "O Lattice continuará sendo executado em segundo plano. Você ainda pode acessar suas ferramentas usando atalhos de teclado.", "Ocultar Lattice", "Todas as Ferramentas",
            "O ícone na barra de menus sempre abre a janela flutuante.", "Mesmo atalho que abre o Lattice. Altere em Geral."]
        case .tr: values = ["Menü çubuğu simgesini göster", "Aksesuar pili",
            "Bluetooth aksesuarlarının pil düzeylerini okur. Her şey Mac’inizde kalır.",
            "Lattice’ı şurada aç", "Lattice’ı kısayolla aç",
            "Lattice Gizlenecek", "Lattice arka planda çalışmaya devam edecek. Araçlarınıza klavye kısayollarını kullanarak erişmeye devam edebilirsiniz.", "Lattice’ı Gizle", "Tüm Araçlar",
            "Menü çubuğu simgesi her zaman kayan pencereyi açar.", "Lattice’ı açan kısayolla aynı. Genel’de değiştirin."]
        case .ru: values = ["Показывать значок в строке меню", "Батарея аксессуаров",
            "Читает уровень заряда Bluetooth-аксессуаров. Всё остаётся на вашем Mac.",
            "Открывать Lattice в", "Открывать Lattice сочетанием клавиш",
            "Lattice будет скрыт", "Lattice продолжит работать в фоновом режиме. Вы по-прежнему можете открывать инструменты с помощью горячих клавиш.", "Скрыть Lattice", "Все инструменты",
            "Значок в строке меню всегда открывает плавающее окно.", "То же сочетание, что открывает Lattice. Изменить можно в разделе «Основное»."]
        case .es: values = ["Mostrar el icono en la barra de menús", "Batería de accesorios",
            "Lee la batería de los accesorios Bluetooth. Todo permanece en tu Mac.",
            "Abrir Lattice en", "Abrir Lattice con atajo",
            "Lattice se ocultará", "Lattice seguirá ejecutándose en segundo plano. Aún puedes acceder a tus herramientas mediante atajos de teclado.", "Ocultar Lattice", "Todas las herramientas",
            "El icono de la barra de menús siempre abre la ventana flotante.", "El mismo atajo que abre Lattice. Cámbialo en General."]
        case .sk: values = ["Zobraziť ikonu v lište", "Batéria príslušenstva",
            "Číta stav batérie Bluetooth príslušenstva. Všetko zostáva na vašom Macu.",
            "Otvárať Lattice v", "Otvoriť Lattice pomocou skratky",
            "Lattice bude skrytý", "Lattice bude naďalej bežať na pozadí. K svojim nástrojom máte naďalej prístup pomocou klávesových skratiek.", "Skryť Lattice", "Všetky nástroje",
            "Ikona v lište vždy otvorí plávajúce okno.", "Rovnaká skratka, ktorá otvára Lattice. Zmeníte ju v časti Všeobecné."]
        case .de: values = ["Symbol in der Menüleiste anzeigen", "Zubehörbatterie",
            "Liest den Batteriestand von Bluetooth-Zubehör. Alles bleibt auf deinem Mac.",
            "Lattice öffnen in", "Lattice mit Kurzbefehl öffnen",
            "Lattice wird ausgeblendet", "Lattice läuft weiterhin im Hintergrund. Du kannst deine Werkzeuge weiterhin über Tastaturkurzbefehle aufrufen.", "Lattice ausblenden", "Alle Werkzeuge",
            "Das Symbol in der Menüleiste öffnet immer das schwebende Fenster.", "Derselbe Kurzbefehl, der Lattice öffnet. Ändere ihn unter „Allgemein“."]
        case .fr: values = ["Afficher l’icône dans la barre des menus", "Batterie des accessoires",
            "Lit le niveau de batterie des accessoires Bluetooth. Tout reste sur votre Mac.",
            "Ouvrir Lattice dans", "Ouvrir Lattice avec un raccourci",
            "Lattice sera masqué", "Lattice continuera de s’exécuter en arrière-plan. Vous pouvez toujours accéder à vos outils à l’aide de raccourcis clavier.", "Masquer Lattice", "Tous les outils",
            "L’icône de la barre des menus ouvre toujours la fenêtre flottante.", "Le même raccourci que pour ouvrir Lattice. Modifiez-le dans Général."]
        case .it: values = ["Mostra l’icona nella barra dei menu", "Batteria degli accessori",
            "Legge la batteria degli accessori Bluetooth. Tutto rimane sul Mac.",
            "Apri Lattice in", "Apri Lattice con abbreviazione",
            "Lattice verrà nascosto", "Lattice continuerà a funzionare in background. Puoi comunque accedere ai tuoi strumenti tramite le abbreviazioni da tastiera.", "Nascondi Lattice", "Tutti gli strumenti",
            "L’icona nella barra dei menu apre sempre la finestra mobile.", "La stessa abbreviazione che apre Lattice. Modificala in Generali."]
        case .ja: values = ["メニューバーにアイコンを表示", "アクセサリのバッテリー",
            "Bluetoothアクセサリのバッテリー残量を読み取ります。すべての情報はMac内に保存されます。",
            "Lattice の表示先", "ショートカットで Lattice を開く",
            "Lattice が非表示になります", "Lattice はバックグラウンドで実行され続けます。キーボードショートカットを使用してツールにアクセスできます。", "Lattice を非表示にする", "すべてのツール",
            "メニューバーのアイコンは常にフローティングウインドウを開きます。", "Lattice を開くショートカットと同じです。「一般」で変更できます。"]
        case .ko: values = ["메뉴 막대 아이콘 표시", "액세서리 배터리",
            "Bluetooth 액세서리의 배터리 잔량을 읽습니다. 모든 정보는 Mac에만 보관됩니다.",
            "Lattice 열기 위치", "단축키로 Lattice 열기",
            "Lattice가 숨겨집니다", "Lattice는 백그라운드에서 계속 실행됩니다. 키보드 단축키를 사용하여 도구에 계속 접근할 수 있습니다.", "Lattice 숨기기", "모든 도구",
            "메뉴 막대 아이콘은 항상 플로팅 윈도우를 엽니다.", "Lattice를 여는 단축키와 같습니다. 일반에서 변경할 수 있습니다."]
        case .zhHans: values = ["显示菜单栏图标", "配件电池",
            "读取蓝牙配件的电量。所有信息仅保存在你的 Mac 上。",
            "Lattice 打开位置", "使用快捷键打开 Lattice",
            "Lattice 将被隐藏", "Lattice 将继续在后台运行。你仍可以使用键盘快捷键访问工具。", "隐藏 Lattice", "所有工具",
            "菜单栏图标始终打开浮动窗口。", "与打开 Lattice 的快捷键相同，可在“通用”中更改。"]
        case .zhTW: values = ["顯示選單列圖示", "配件電池",
            "讀取藍牙配件的電量。所有資訊僅保留在你的 Mac 上。",
            "Lattice 開啟位置", "使用快速鍵開啟 Lattice",
            "Lattice 將被隱藏", "Lattice 將繼續在背景執行。你仍可使用鍵盤快速鍵存取工具。", "隱藏 Lattice", "所有工具",
            "選單列圖示一律開啟浮動視窗。", "與開啟 Lattice 的快速鍵相同，可在「通用」中更改。"]
        case .zhHK: values = ["顯示選單列圖示", "配件電池",
            "讀取藍牙配件電量。所有資料只保留在你的 Mac。",
            "Lattice 開啟位置", "使用快捷鍵開啟 Lattice",
            "Lattice 將被隱藏", "Lattice 會繼續在背景運行。你仍可使用鍵盤快速鍵存取工具。", "隱藏 Lattice", "所有工具",
            "選單列圖示一律開啟浮動視窗。", "與開啟 Lattice 的快捷鍵相同，可在「通用」中更改。"]
        case .uk: values = ["Показувати значок у смузі меню", "Батарея аксесуарів",
            "Читає заряд Bluetooth-аксесуарів. Усе залишається на вашому Mac.",
            "Відкривати Lattice у", "Відкривати Lattice комбінацією клавіш",
            "Lattice буде сховано", "Lattice продовжуватиме працювати у фоновому режимі. Ви все ще можете отримувати доступ до інструментів за допомогою комбінацій клавіш.", "Сховати Lattice", "Усі інструменти",
            "Значок у смузі меню завжди відкриває рухоме вікно.", "Та сама комбінація, що відкриває Lattice. Змінити можна в розділі «Загальне»."]
        }
        return values[key.rawValue]
    }
}
