// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji
import Foundation

enum SettingsOwnershipStrings {
    static func audioInput(_ language: AppLanguage) -> (level: String, muted: String, unmuted: String) {
        switch language {
        case .enUS: return ("Input level", "Muted", "Unmuted")
        case .ptBR: return ("Nível de entrada", "Silenciado", "Ativo")
        case .es: return ("Nivel de entrada", "Silenciado", "Sin silenciar")
        case .de: return ("Eingangspegel", "Stumm", "Nicht stumm")
        case .fr: return ("Niveau d’entrée", "En sourdine", "Micro actif")
        case .it: return ("Livello di ingresso", "Disattivato", "Attivo")
        case .ja: return ("入力レベル", "ミュート中", "ミュート解除")
        case .ko: return ("입력 음량", "음소거됨", "음소거 해제됨")
        case .zhHans: return ("输入音量", "已静音", "未静音")
        case .zhTW, .zhHK: return ("輸入音量", "已靜音", "未靜音")
        case .ru: return ("Уровень входа", "Звук выключен", "Звук включён")
        case .uk: return ("Рівень входу", "Звук вимкнено", "Звук увімкнено")
        case .tr: return ("Giriş düzeyi", "Sessiz", "Ses açık")
        case .sk: return ("Vstupná úroveň", "Stlmené", "Nestlmené")
        }
    }

    static func micMuteCaveat(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Mutes system mic input. Siri, Voice Memos, and some dictation apps may ignore it."
        case .ptBR: return "Silencia a entrada do sistema. A Siri, o Gravador e alguns apps de ditado podem ignorar."
        case .es: return "Silencia la entrada del sistema. Siri, Notas de Voz y algunas apps de dictado pueden ignorarlo."
        case .de: return "Schaltet den Systemeingang stumm. Siri, Sprachmemos und manche Diktier-Apps ignorieren dies."
        case .fr: return "Coupe l’entrée système. Siri, Dictaphone et certaines apps de dictée peuvent l’ignorer."
        case .it: return "Disattiva l’ingresso di sistema. Siri, Memo Vocali e alcune app di dettatura possono ignorarlo."
        case .ja: return "システムのマイク入力を消音します。Siri、ボイスメモ、一部の音声入力アプリは無視する場合があります。"
        case .ko: return "시스템 마이크 입력을 음소거합니다. Siri, 음성 메모 및 일부 받아쓰기 앱은 이를 무시할 수 있습니다."
        case .zhHans: return "静音系统麦克风输入。Siri、语音备忘录及部分听写应用可能会忽略此设置。"
        case .zhTW, .zhHK: return "靜音系統麥克風輸入。Siri、語音備忘錄及部分聽寫應用程式可能會忽略此設定。"
        case .ru: return "Отключает системный микрофон. Siri, Диктофон и некоторые приложения диктовки могут игнорировать это."
        case .uk: return "Вимикає системний мікрофон. Siri, Диктофон і деякі програми диктування можуть ігнорувати це."
        case .tr: return "Sistem mikrofon girişini sessize alır. Siri, Sesli Notlar ve bazı dikte uygulamaları bunu yok sayabilir."
        case .sk: return "Stlmí systémový vstup mikrofónu. Siri, Diktafón a niektoré diktovacie aplikácie to môžu ignorovať."
        }
    }

    static func micInputNotSupported(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Not supported by this device"
        case .ptBR: return "Não suportado por este dispositivo"
        case .es: return "No compatible con este dispositivo"
        case .de: return "Von diesem Gerät nicht unterstützt"
        case .fr: return "Non pris en charge par cet appareil"
        case .it: return "Non supportato da questo dispositivo"
        case .ja: return "このデバイスでは非対応"
        case .ko: return "이 기기에서 지원되지 않음"
        case .zhHans: return "此设备不支持"
        case .zhTW, .zhHK: return "此裝置不支援"
        case .ru: return "Не поддерживается этим устройством"
        case .uk: return "Не підтримується цим пристроєм"
        case .tr: return "Bu aygıt tarafından desteklenmiyor"
        case .sk: return "Toto zariadenie to nepodporuje"
        }
    }

    static func micMuteUnsupportedHUD(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Can’t mute this microphone"
        case .ptBR: return "Não é possível silenciar este microfone"
        case .es: return "No se puede silenciar este micrófono"
        case .de: return "Dieses Mikrofon kann nicht stummgeschaltet werden"
        case .fr: return "Impossible de couper ce micro"
        case .it: return "Impossibile disattivare questo microfono"
        case .ja: return "このマイクは消音できません"
        case .ko: return "이 마이크는 음소거할 수 없습니다"
        case .zhHans: return "无法静音此麦克风"
        case .zhTW, .zhHK: return "無法靜音此麥克風"
        case .ru: return "Невозможно отключить этот микрофон"
        case .uk: return "Неможливо вимкнути цей мікрофон"
        case .tr: return "Bu mikrofon sessize alınamıyor"
        case .sk: return "Tento mikrofón nemožno stlmiť"
        }
    }

    static func enabled(_ name: String, _ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "\(name) enabled"
        case .ptBR: return "\(name) ativado"
        case .tr: return "\(name) etkinleştirildi"
        case .ru: return "\(name) включено"
        case .es: return "\(name) activado"
        case .sk: return "\(name) zapnuté"
        case .de: return "\(name) aktiviert"
        case .fr: return "\(name) activé"
        case .it: return "\(name) attivato"
        case .ja: return "\(name)を有効にしました"
        case .ko: return "\(name) 활성화됨"
        case .zhHans: return "已启用\(name)"
        case .zhTW, .zhHK: return "已啟用\(name)"
        case .uk: return "\(name) увімкнено"
        }
    }

    static func enable(_ name: String, _ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Enable \(name)"
        case .ptBR: return "Ativar \(name)"
        case .tr: return "\(name) özelliğini etkinleştir"
        case .ru: return "Включить \(name)"
        case .es: return "Activar \(name)"
        case .sk: return "Zapnúť \(name)"
        case .de: return "\(name) aktivieren"
        case .fr: return "Activer \(name)"
        case .it: return "Abilita \(name)"
        case .ja: return "\(name)を有効にする"
        case .ko: return "\(name) 활성화"
        case .zhHans: return "启用\(name)"
        case .zhTW, .zhHK: return "啟用\(name)"
        case .uk: return "Увімкнути \(name)"
        }
    }

    enum Key: Int { case utilities, fileCache, dmgInstaller, showIsland, clipboardCaption, cacheCaption,
                         compact, regular, displayStyle,
                         shortcutTarget, shortcutTargetCaption, dynamicIsland, floatingWindow, automatic, openIn,
                         alwaysFloating, alwaysFloatingCaption, hubIslandCaption }

    static func text(_ key: Key, _ language: AppLanguage) -> String {
        let values: [String]
        switch language {
        case .enUS: values = ["Utilities", "File Cache", "DMG Installer", "Show on Dynamic Island",
            "Stores clipboard history. Everything stays local.", "Drag and drop files for quick access.",
            "Compact", "Regular", "Display style",
            "Shortcut opens Lattice Hub in", "Only applies to the keyboard shortcut.", "Dynamic Island", "Floating Window", "Automatic", "Open in",
            "Always open in floating window", "Bypasses Dynamic Island and opens a floating window on all displays.",
            "Opens in the Dynamic Island when available."]
        case .ptBR: values = ["Utilitários", "Cache de arquivos", "Instalador de DMG", "Mostrar na Ilha Dinâmica",
            "Salva o histórico da área de transferência. Tudo fica local.", "Arraste e solte arquivos para acesso rápido.",
            "Compacto", "Normal", "Estilo de exibição",
            "Atalho abre o Lattice Hub em", "Aplica-se apenas ao atalho de teclado.", "Ilha Dinâmica", "Janela flutuante", "Automático", "Abrir em",
            "Sempre abrir em janela flutuante", "Ignora a Ilha Dinâmica e abre em janela flutuante em todas as telas.",
            "Abre na Ilha Dinâmica quando disponível."]
        case .tr: values = ["Araçlar", "Dosya önbelleği", "DMG Yükleyici", "Dinamik Ada’da göster",
            "Pano geçmişini saklar. Her şey yerel kalır.", "Hızlı erişim için dosyaları sürükleyip bırakın.",
            "Kompakt", "Normal", "Görünüm stili",
            "Kısayol Lattice Merkezi’ni şurada açar", "Yalnızca klavye kısayolu için geçerlidir.", "Dinamik Ada", "Kayan pencere", "Otomatik", "Şurada aç",
            "Her zaman kayan pencerede aç", "Dinamik Ada’yı atlar ve tüm ekranlarda kayan pencere açar.",
            "Kullanılabilir olduğunda Dinamik Ada’da açılır."]
        case .ru: values = ["Утилиты", "Кэш файлов", "Установщик DMG", "Показывать в Динамическом острове",
            "Сохраняет историю буфера обмена. Всё остаётся на Mac.", "Перетаскивайте файлы для быстрого доступа.",
            "Компактный", "Обычный", "Стиль отображения",
            "Сочетание клавиш открывает Центр Lattice в", "Применяется только к сочетанию клавиш.", "Динамический остров", "Плавающее окно", "Автоматически", "Открывать в",
            "Всегда открывать в плавающем окне", "Игнорирует Динамический остров и открывает плавающее окно на всех экранах.",
            "Открывается в Динамическом острове, если доступно."]
        case .es: values = ["Utilidades", "Caché de archivos", "Instalador de DMG", "Mostrar en Isla Dinámica",
            "Guarda el historial del portapapeles. Todo permanece local.", "Arrastra y suelta archivos para acceder rápidamente.",
            "Compacto", "Normal", "Estilo de visualización",
            "El atajo abre Lattice Hub en", "Solo se aplica al atajo de teclado.", "Isla Dinámica", "Ventana flotante", "Automático", "Abrir en",
            "Abrir siempre en ventana flotante", "Omite Isla Dinámica y abre una ventana flotante en todas las pantallas.",
            "Se abre en Isla Dinámica cuando esté disponible."]
        case .sk: values = ["Nástroje", "Vyrovnávacia pamäť súborov", "Inštalátor DMG", "Zobraziť v Dynamickom ostrove",
            "Ukladá históriu schránky. Všetko zostáva lokálne.", "Presuňte súbory pre rýchly prístup.",
            "Kompaktné", "Bežné", "Štýl zobrazenia",
            "Skratka otvorí Centrum Lattice v", "Platí len pre klávesovú skratku.", "Dynamický ostrov", "Plávajúce okno", "Automaticky", "Otvoriť v",
            "Vždy otvárať v plávajúcom okne", "Obíde Dynamický ostrov a otvorí plávajúce okno na všetkých obrazovkách.",
            "Otvorí sa v Dynamickom ostrovee, keď je k dispozícii."]
        case .de: values = ["Dienstprogramme", "Dateicache", "DMG-Installer", "In Dynamic Island anzeigen",
            "Speichert den Zwischenablageverlauf. Alles bleibt lokal.", "Dateien für schnellen Zugriff hierher ziehen.",
            "Kompakt", "Normal", "Darstellungsstil",
            "Kurzbefehl öffnet Lattice Hub in", "Gilt nur für den Tastaturkurzbefehl.", "Dynamic Island", "Schwebendes Fenster", "Automatisch", "Öffnen in",
            "Immer im schwebenden Fenster öffnen", "Umgeht Dynamic Island und öffnet ein schwebendes Fenster auf allen Displays.",
            "Öffnet sich auf der Dynamic Island, wenn verfügbar."]
        case .fr: values = ["Utilitaires", "Cache de fichiers", "Installateur DMG", "Afficher dans Dynamic Island",
            "Conserve l’historique du presse-papiers. Tout reste local.", "Glissez-déposez des fichiers pour un accès rapide.",
            "Compact", "Normal", "Style d’affichage",
            "Le raccourci ouvre Lattice Hub dans", "S’applique uniquement au raccourci clavier.", "Dynamic Island", "Fenêtre flottante", "Automatique", "Ouvrir dans",
            "Toujours ouvrir dans une fenêtre flottante", "Ignore Dynamic Island et ouvre une fenêtre flottante sur tous les écrans.",
            "S’ouvre sur la Dynamic Island lorsque disponible."]
        case .it: values = ["Utilità", "Cache file", "Installer DMG", "Mostra in Dynamic Island",
            "Salva la cronologia degli appunti. Tutto rimane locale.", "Trascina i file per accedervi rapidamente.",
            "Compatto", "Normale", "Stile di visualizzazione",
            "La scorciatoia apre Lattice Hub in", "Si applica solo alla scorciatoia da tastiera.", "Dynamic Island", "Finestra mobile", "Automatico", "Apri in",
            "Apri sempre in una finestra mobile", "Ignora Dynamic Island e apre una finestra mobile su tutti gli schermi.",
            "Si apre nella Dynamic Island quando disponibile."]
        case .ja: values = ["ユーティリティ", "ファイルキャッシュ", "DMGインストーラ", "Dynamic Islandに表示",
            "クリップボードの履歴を保存します。すべてローカルに保存されます。", "ファイルをドラッグ＆ドロップしてすばやくアクセスできます。",
            "コンパクト", "標準", "表示スタイル",
            "ショートカットのLattice ハブ表示先", "キーボードショートカットにのみ適用されます。", "Dynamic Island", "フローティングウインドウ", "自動", "表示先",
            "常にフローティングウインドウで開く", "Dynamic Islandをバイパスし、すべてのディスプレイでフローティングウインドウを開きます。",
            "利用可能な場合はDynamic Islandで開きます。"]
        case .ko: values = ["유틸리티", "파일 캐시", "DMG 설치 프로그램", "Dynamic Island에 표시",
            "클립보드 기록을 저장합니다. 모든 내용은 로컬에 보관됩니다.", "파일을 드래그 앤 드롭하여 빠르게 접근하세요.",
            "간결하게", "보통", "표시 스타일",
            "단축키로 Lattice 허브 열기 위치", "키보드 단축키에만 적용됩니다.", "Dynamic Island", "플로팅 윈도우", "자동", "열기 위치",
            "항상 플로팅 윈도우로 열기", "Dynamic Island를 건너뛰고 모든 디스플레이에서 플로팅 윈도우를 엽니다.",
            "사용 가능한 경우 Dynamic Island에서 열립니다."]
        case .zhHans: values = ["实用工具", "文件缓存", "DMG 安装器", "在灵动岛上显示",
            "保存剪贴板历史记录。所有内容都保存在本地。", "拖放文件以便快速访问。", "紧凑", "常规", "显示样式",
            "快捷键打开 Lattice 主菜单 于", "仅适用于键盘快捷键。", "灵动岛", "浮动窗口", "自动", "打开于",
            "总是在浮动窗口中打开", "绕过灵动岛并在所有显示器上打开浮动窗口。",
            "可用时在灵动岛中打开。"]
        case .zhTW: values = ["工具程式", "檔案快取", "DMG 安裝程式", "在動態島上顯示",
            "儲存剪貼簿歷史記錄。所有內容皆保留於本機。", "拖放檔案以便快速存取。", "精簡", "一般", "顯示樣式",
            "快速鍵開啟 Lattice 主選單 於", "僅適用於鍵盤快速鍵。", "動態島", "浮動視窗", "自動", "開啟於",
            "一律在浮動視窗中開啟", "略過動態島並在所有顯示器上開啟浮動視窗。",
            "可用時在動態島中開啟。"]
        case .zhHK: values = ["工具程式", "檔案快取", "DMG 安裝程式", "在動態島顯示",
            "儲存剪貼簿記錄。所有內容都保留在本機。", "拖放檔案以便快速存取。", "精簡", "一般", "顯示樣式",
            "快速鍵開啟 Lattice 主選單 於", "僅適用於鍵盤快速鍵。", "動態島", "浮動視窗", "自動", "開啟於",
            "一律在浮動視窗中開啟", "略過動態島並在所有顯示器開啟浮動視窗。",
            "可用時在動態島中開啟。"]
        case .uk: values = ["Утиліти", "Кеш файлів", "Інсталятор DMG", "Показувати в Динамічному острові",
            "Зберігає історію буфера обміну. Усе залишається локально.", "Перетягуйте файли для швидкого доступу.",
            "Компактний", "Звичайний", "Стиль відображення",
            "Комбінація клавіш відкриває Центр Lattice у", "Застосовується лише до комбінації клавіш.", "Динамічний острів", "Рухоме вікно", "Автоматично", "Відкривати у",
            "Завжди відкривати в рухомому вікні", "Оминає Динамічний острів і відкриває рухоме вікно на всіх дисплеях.",
            "Відкривається в Динамічному острові, коли доступно."]
        }
        return values[key.rawValue]
    }
}

extension Strings {
    var micMuteUnsupportedHUD: String {
        SettingsOwnershipStrings.micMuteUnsupportedHUD(L10n.shared.language)
    }
}
