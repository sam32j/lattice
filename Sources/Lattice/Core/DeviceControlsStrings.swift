// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Copy for the Device Controls surface (Dynamic Island and Lattice Hub).
struct DeviceControlsStrings {
    let brightness: String
    let display: String
    let toggleKeyboardBacklight: String
    let keyboard: String
    let audioOutput: String
    let output: String
    let appVolumes: String
    let activeCountFormat: String
    let appVolumesActiveA11yFormat: String
    let systemSounds: String
    let muteOutput: String
    let unmuteOutput: String
    let volume: String
    let audioInput: String
    let microphone: String
    let inputLevel: String
    let activeTotalFormat: String
    let hideInactiveApps: String
    let showInactiveApps: String
    let noAppPlaying: String
    let appVolumeTitleFormat: String
    let muteAppFormat: String
    let resetAppVolumeFormat: String
    let percentBoostedFormat: String
    let percentFormat: String

    static func localized(_ language: AppLanguage) -> DeviceControlsStrings {
        switch language {
        case .enUS: return .enUS
        case .ptBR: return .ptBR
        case .es: return .es
        case .sk: return .sk
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ru: return .ru
        case .tr: return .tr
        case .ja: return .ja
        case .ko: return .ko
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }

    private static let enUS = DeviceControlsStrings(
        brightness: "Brightness",
        display: "Display",
        toggleKeyboardBacklight: "Toggle keyboard backlight",
        keyboard: "Keyboard",
        audioOutput: "Audio Output",
        output: "Output",
        appVolumes: "App Volumes",
        activeCountFormat: "%d active",
        appVolumesActiveA11yFormat: "App Volumes, %d active",
        systemSounds: "System Sounds",
        muteOutput: "Mute output",
        unmuteOutput: "Unmute output",
        volume: "Volume",
        audioInput: "Audio Input",
        microphone: "Microphone",
        inputLevel: "Input level",
        activeTotalFormat: "%1$d active · %2$d total",
        hideInactiveApps: "Hide inactive apps",
        showInactiveApps: "Show inactive apps",
        noAppPlaying: "No app playing",
        appVolumeTitleFormat: "%@ volume",
        muteAppFormat: "Mute %@",
        resetAppVolumeFormat: "Reset %@ volume to 100%%",
        percentBoostedFormat: "%d percent, boosted",
        percentFormat: "%d percent"
    )

    private static let ptBR = DeviceControlsStrings(
        brightness: "Brilho",
        display: "Tela",
        toggleKeyboardBacklight: "Alternar luz de fundo do teclado",
        keyboard: "Teclado",
        audioOutput: "Saída de áudio",
        output: "Saída",
        appVolumes: "Volume dos apps",
        activeCountFormat: "%d ativos",
        appVolumesActiveA11yFormat: "Volume dos apps, %d ativos",
        systemSounds: "Sons do sistema",
        muteOutput: "Silenciar saída",
        unmuteOutput: "Ativar som da saída",
        volume: "Volume",
        audioInput: "Entrada de áudio",
        microphone: "Microfone",
        inputLevel: "Nível de entrada",
        activeTotalFormat: "%1$d ativos · %2$d no total",
        hideInactiveApps: "Ocultar apps inativos",
        showInactiveApps: "Mostrar apps inativos",
        noAppPlaying: "Nenhum app reproduzindo",
        appVolumeTitleFormat: "Volume de %@",
        muteAppFormat: "Silenciar %@",
        resetAppVolumeFormat: "Redefinir volume de %@ para 100%%",
        percentBoostedFormat: "%d por cento, amplificado",
        percentFormat: "%d por cento"
    )

    private static let es = DeviceControlsStrings(
        brightness: "Brillo",
        display: "Pantalla",
        toggleKeyboardBacklight: "Alternar retroiluminación del teclado",
        keyboard: "Teclado",
        audioOutput: "Salida de audio",
        output: "Salida",
        appVolumes: "Volumen de apps",
        activeCountFormat: "%d activas",
        appVolumesActiveA11yFormat: "Volumen de apps, %d activas",
        systemSounds: "Sonidos del sistema",
        muteOutput: "Silenciar salida",
        unmuteOutput: "Activar sonido de salida",
        volume: "Volumen",
        audioInput: "Entrada de audio",
        microphone: "Micrófono",
        inputLevel: "Nivel de entrada",
        activeTotalFormat: "%1$d activas · %2$d en total",
        hideInactiveApps: "Ocultar apps inactivas",
        showInactiveApps: "Mostrar apps inactivas",
        noAppPlaying: "Ninguna app reproduciendo",
        appVolumeTitleFormat: "Volumen de %@",
        muteAppFormat: "Silenciar %@",
        resetAppVolumeFormat: "Restablecer volumen de %@ al 100%%",
        percentBoostedFormat: "%d por ciento, amplificado",
        percentFormat: "%d por ciento"
    )

    private static let sk = DeviceControlsStrings(
        brightness: "Jas",
        display: "Displej",
        toggleKeyboardBacklight: "Prepnúť podsvietenie klávesnice",
        keyboard: "Klávesnica",
        audioOutput: "Zvukový výstup",
        output: "Výstup",
        appVolumes: "Hlasitosť aplikácií",
        activeCountFormat: "%d aktívnych",
        appVolumesActiveA11yFormat: "Hlasitosť aplikácií, %d aktívnych",
        systemSounds: "Systémové zvuky",
        muteOutput: "Stlmiť výstup",
        unmuteOutput: "Zrušiť stlmenie výstupu",
        volume: "Hlasitosť",
        audioInput: "Zvukový vstup",
        microphone: "Mikrofón",
        inputLevel: "Vstupná úroveň",
        activeTotalFormat: "%1$d aktívnych · %2$d spolu",
        hideInactiveApps: "Skryť neaktívne aplikácie",
        showInactiveApps: "Zobraziť neaktívne aplikácie",
        noAppPlaying: "Žiadna aplikácia neprehráva",
        appVolumeTitleFormat: "Hlasitosť %@",
        muteAppFormat: "Stlmiť %@",
        resetAppVolumeFormat: "Obnoviť hlasitosť %@ na 100%%",
        percentBoostedFormat: "%d percent, zosilnené",
        percentFormat: "%d percent"
    )

    private static let de = DeviceControlsStrings(
        brightness: "Helligkeit",
        display: "Display",
        toggleKeyboardBacklight: "Tastaturbeleuchtung umschalten",
        keyboard: "Tastatur",
        audioOutput: "Audioausgabe",
        output: "Ausgabe",
        appVolumes: "App-Lautstärke",
        activeCountFormat: "%d aktiv",
        appVolumesActiveA11yFormat: "App-Lautstärke, %d aktiv",
        systemSounds: "Systemtöne",
        muteOutput: "Ausgabe stummschalten",
        unmuteOutput: "Stummschaltung aufheben",
        volume: "Lautstärke",
        audioInput: "Audioeingabe",
        microphone: "Mikrofon",
        inputLevel: "Eingangspegel",
        activeTotalFormat: "%1$d aktiv · %2$d gesamt",
        hideInactiveApps: "Inaktive Apps ausblenden",
        showInactiveApps: "Inaktive Apps einblenden",
        noAppPlaying: "Keine App gibt Ton wieder",
        appVolumeTitleFormat: "Lautstärke von %@",
        muteAppFormat: "%@ stummschalten",
        resetAppVolumeFormat: "Lautstärke von %@ auf 100%% zurücksetzen",
        percentBoostedFormat: "%d Prozent, verstärkt",
        percentFormat: "%d Prozent"
    )

    private static let fr = DeviceControlsStrings(
        brightness: "Luminosité",
        display: "Écran",
        toggleKeyboardBacklight: "Activer ou désactiver le rétroéclairage du clavier",
        keyboard: "Clavier",
        audioOutput: "Sortie audio",
        output: "Sortie",
        appVolumes: "Volume des apps",
        activeCountFormat: "%d actives",
        appVolumesActiveA11yFormat: "Volume des apps, %d actives",
        systemSounds: "Sons du système",
        muteOutput: "Couper la sortie",
        unmuteOutput: "Réactiver la sortie",
        volume: "Volume",
        audioInput: "Entrée audio",
        microphone: "Microphone",
        inputLevel: "Niveau d’entrée",
        activeTotalFormat: "%1$d actives · %2$d au total",
        hideInactiveApps: "Masquer les apps inactives",
        showInactiveApps: "Afficher les apps inactives",
        noAppPlaying: "Aucune app en lecture",
        appVolumeTitleFormat: "Volume de %@",
        muteAppFormat: "Couper le son de %@",
        resetAppVolumeFormat: "Réinitialiser le volume de %@ à 100%%",
        percentBoostedFormat: "%d pour cent, amplifié",
        percentFormat: "%d pour cent"
    )

    private static let it = DeviceControlsStrings(
        brightness: "Luminosità",
        display: "Schermo",
        toggleKeyboardBacklight: "Attiva o disattiva la retroilluminazione della tastiera",
        keyboard: "Tastiera",
        audioOutput: "Uscita audio",
        output: "Uscita",
        appVolumes: "Volume app",
        activeCountFormat: "%d attive",
        appVolumesActiveA11yFormat: "Volume app, %d attive",
        systemSounds: "Suoni di sistema",
        muteOutput: "Disattiva audio in uscita",
        unmuteOutput: "Riattiva audio in uscita",
        volume: "Volume",
        audioInput: "Ingresso audio",
        microphone: "Microfono",
        inputLevel: "Livello di ingresso",
        activeTotalFormat: "%1$d attive · %2$d totali",
        hideInactiveApps: "Nascondi app inattive",
        showInactiveApps: "Mostra app inattive",
        noAppPlaying: "Nessuna app in riproduzione",
        appVolumeTitleFormat: "Volume di %@",
        muteAppFormat: "Disattiva audio di %@",
        resetAppVolumeFormat: "Ripristina il volume di %@ al 100%%",
        percentBoostedFormat: "%d percento, amplificato",
        percentFormat: "%d percento"
    )

    private static let ru = DeviceControlsStrings(
        brightness: "Яркость",
        display: "Дисплей",
        toggleKeyboardBacklight: "Переключить подсветку клавиатуры",
        keyboard: "Клавиатура",
        audioOutput: "Аудиовыход",
        output: "Выход",
        appVolumes: "Громкость приложений",
        activeCountFormat: "Активно: %d",
        appVolumesActiveA11yFormat: "Громкость приложений, активно: %d",
        systemSounds: "Системные звуки",
        muteOutput: "Выключить звук выхода",
        unmuteOutput: "Включить звук выхода",
        volume: "Громкость",
        audioInput: "Аудиовход",
        microphone: "Микрофон",
        inputLevel: "Уровень входа",
        activeTotalFormat: "Активно: %1$d · всего: %2$d",
        hideInactiveApps: "Скрыть неактивные приложения",
        showInactiveApps: "Показать неактивные приложения",
        noAppPlaying: "Нет воспроизводящих приложений",
        appVolumeTitleFormat: "Громкость %@",
        muteAppFormat: "Выключить звук %@",
        resetAppVolumeFormat: "Сбросить громкость %@ до 100%%",
        percentBoostedFormat: "%d процентов, усилено",
        percentFormat: "%d процентов"
    )

    private static let tr = DeviceControlsStrings(
        brightness: "Parlaklık",
        display: "Ekran",
        toggleKeyboardBacklight: "Klavye arka ışığını aç veya kapat",
        keyboard: "Klavye",
        audioOutput: "Ses Çıkışı",
        output: "Çıkış",
        appVolumes: "Uygulama Sesleri",
        activeCountFormat: "%d etkin",
        appVolumesActiveA11yFormat: "Uygulama Sesleri, %d etkin",
        systemSounds: "Sistem Sesleri",
        muteOutput: "Çıkışı sessize al",
        unmuteOutput: "Çıkışın sesini aç",
        volume: "Ses",
        audioInput: "Ses Girişi",
        microphone: "Mikrofon",
        inputLevel: "Giriş düzeyi",
        activeTotalFormat: "%1$d etkin · %2$d toplam",
        hideInactiveApps: "Etkin olmayan uygulamaları gizle",
        showInactiveApps: "Etkin olmayan uygulamaları göster",
        noAppPlaying: "Ses çalan uygulama yok",
        appVolumeTitleFormat: "%@ sesi",
        muteAppFormat: "%@ sesini kapat",
        resetAppVolumeFormat: "%@ sesini %%100’e sıfırla",
        percentBoostedFormat: "Yüzde %d, artırılmış",
        percentFormat: "Yüzde %d"
    )

    private static let ja = DeviceControlsStrings(
        brightness: "明るさ",
        display: "ディスプレイ",
        toggleKeyboardBacklight: "キーボードバックライトを切り替え",
        keyboard: "キーボード",
        audioOutput: "オーディオ出力",
        output: "出力",
        appVolumes: "アプリの音量",
        activeCountFormat: "%d件が再生中",
        appVolumesActiveA11yFormat: "アプリの音量、%d件が再生中",
        systemSounds: "システムサウンド",
        muteOutput: "出力を消音",
        unmuteOutput: "出力の消音を解除",
        volume: "音量",
        audioInput: "オーディオ入力",
        microphone: "マイク",
        inputLevel: "入力レベル",
        activeTotalFormat: "%1$d件が再生中 · 合計%2$d件",
        hideInactiveApps: "非アクティブなアプリを隠す",
        showInactiveApps: "非アクティブなアプリを表示",
        noAppPlaying: "再生中のアプリはありません",
        appVolumeTitleFormat: "%@の音量",
        muteAppFormat: "%@を消音",
        resetAppVolumeFormat: "%@の音量を100%%にリセット",
        percentBoostedFormat: "%dパーセント、ブースト中",
        percentFormat: "%dパーセント"
    )

    private static let ko = DeviceControlsStrings(
        brightness: "밝기",
        display: "디스플레이",
        toggleKeyboardBacklight: "키보드 백라이트 전환",
        keyboard: "키보드",
        audioOutput: "오디오 출력",
        output: "출력",
        appVolumes: "앱 음량",
        activeCountFormat: "%d개 활성",
        appVolumesActiveA11yFormat: "앱 음량, %d개 활성",
        systemSounds: "시스템 사운드",
        muteOutput: "출력 음소거",
        unmuteOutput: "출력 음소거 해제",
        volume: "음량",
        audioInput: "오디오 입력",
        microphone: "마이크",
        inputLevel: "입력 음량",
        activeTotalFormat: "%1$d개 활성 · 총 %2$d개",
        hideInactiveApps: "비활성 앱 숨기기",
        showInactiveApps: "비활성 앱 보기",
        noAppPlaying: "재생 중인 앱 없음",
        appVolumeTitleFormat: "%@ 음량",
        muteAppFormat: "%@ 음소거",
        resetAppVolumeFormat: "%@ 음량을 100%%로 재설정",
        percentBoostedFormat: "%d퍼센트, 증폭됨",
        percentFormat: "%d퍼센트"
    )

    private static let zhHans = DeviceControlsStrings(
        brightness: "亮度",
        display: "显示器",
        toggleKeyboardBacklight: "切换键盘背光",
        keyboard: "键盘",
        audioOutput: "音频输出",
        output: "输出",
        appVolumes: "应用音量",
        activeCountFormat: "%d 个活跃",
        appVolumesActiveA11yFormat: "应用音量，%d 个活跃",
        systemSounds: "系统提示音",
        muteOutput: "静音输出",
        unmuteOutput: "取消输出静音",
        volume: "音量",
        audioInput: "音频输入",
        microphone: "麦克风",
        inputLevel: "输入音量",
        activeTotalFormat: "%1$d 个活跃 · 共 %2$d 个",
        hideInactiveApps: "隐藏不活跃应用",
        showInactiveApps: "显示不活跃应用",
        noAppPlaying: "暂无正在播放的应用",
        appVolumeTitleFormat: "%@ 音量",
        muteAppFormat: "静音 %@",
        resetAppVolumeFormat: "将 %@ 音量重置为 100%%",
        percentBoostedFormat: "百分之 %d，已增益",
        percentFormat: "百分之 %d"
    )

    private static let zhTW = DeviceControlsStrings(
        brightness: "亮度",
        display: "顯示器",
        toggleKeyboardBacklight: "切換鍵盤背光",
        keyboard: "鍵盤",
        audioOutput: "音訊輸出",
        output: "輸出",
        appVolumes: "應用程式音量",
        activeCountFormat: "%d 個活躍",
        appVolumesActiveA11yFormat: "應用程式音量，%d 個活躍",
        systemSounds: "系統音效",
        muteOutput: "靜音輸出",
        unmuteOutput: "取消輸出靜音",
        volume: "音量",
        audioInput: "音訊輸入",
        microphone: "麥克風",
        inputLevel: "輸入音量",
        activeTotalFormat: "%1$d 個活躍 · 共 %2$d 個",
        hideInactiveApps: "隱藏非活躍應用程式",
        showInactiveApps: "顯示非活躍應用程式",
        noAppPlaying: "沒有正在播放的應用程式",
        appVolumeTitleFormat: "%@ 音量",
        muteAppFormat: "靜音 %@",
        resetAppVolumeFormat: "將 %@ 音量重設為 100%%",
        percentBoostedFormat: "百分之 %d，已增益",
        percentFormat: "百分之 %d"
    )

    private static let zhHK = DeviceControlsStrings(
        brightness: "亮度",
        display: "顯示器",
        toggleKeyboardBacklight: "切換鍵盤背光",
        keyboard: "鍵盤",
        audioOutput: "音訊輸出",
        output: "輸出",
        appVolumes: "應用程式音量",
        activeCountFormat: "%d 個活躍",
        appVolumesActiveA11yFormat: "應用程式音量，%d 個活躍",
        systemSounds: "系統音效",
        muteOutput: "靜音輸出",
        unmuteOutput: "取消輸出靜音",
        volume: "音量",
        audioInput: "音訊輸入",
        microphone: "咪高風",
        inputLevel: "輸入音量",
        activeTotalFormat: "%1$d 個活躍 · 共 %2$d 個",
        hideInactiveApps: "隱藏非活躍應用程式",
        showInactiveApps: "顯示非活躍應用程式",
        noAppPlaying: "沒有正在播放的應用程式",
        appVolumeTitleFormat: "%@ 音量",
        muteAppFormat: "靜音 %@",
        resetAppVolumeFormat: "將 %@ 音量重設為 100%%",
        percentBoostedFormat: "百分之 %d，已增益",
        percentFormat: "百分之 %d"
    )

    private static let uk = DeviceControlsStrings(
        brightness: "Яскравість",
        display: "Дисплей",
        toggleKeyboardBacklight: "Перемкнути підсвічування клавіатури",
        keyboard: "Клавіатура",
        audioOutput: "Аудіовихід",
        output: "Вихід",
        appVolumes: "Гучність програм",
        activeCountFormat: "Активних: %d",
        appVolumesActiveA11yFormat: "Гучність програм, активних: %d",
        systemSounds: "Системні звуки",
        muteOutput: "Вимкнути звук виходу",
        unmuteOutput: "Увімкнути звук виходу",
        volume: "Гучність",
        audioInput: "Аудіовхід",
        microphone: "Мікрофон",
        inputLevel: "Рівень входу",
        activeTotalFormat: "Активних: %1$d · усього: %2$d",
        hideInactiveApps: "Сховати неактивні програми",
        showInactiveApps: "Показати неактивні програми",
        noAppPlaying: "Жодна програма не відтворює звук",
        appVolumeTitleFormat: "Гучність %@",
        muteAppFormat: "Вимкнути звук %@",
        resetAppVolumeFormat: "Скинути гучність %@ до 100%%",
        percentBoostedFormat: "%d відсотків, підсилено",
        percentFormat: "%d відсотків"
    )
}

extension DeviceControlsStrings {
    /// Translates macOS's system-locale built-in display names (such as
    /// "Built-in Retina Display") into the user's chosen in-app language.
    /// External monitor product names are returned unchanged.
    static func localizedDisplayName(_ rawName: String, isBuiltIn: Bool, language: AppLanguage) -> String {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let looksBuiltIn = isBuiltIn || lower.hasPrefix("built-in")
        guard looksBuiltIn else {
            return trimmed == "Display" ? localized(language).display : rawName
        }
        if lower.contains("liquid retina xdr") {
            return builtInLiquidRetinaXDRDisplay(language)
        }
        if lower.contains("liquid retina") {
            return builtInLiquidRetinaDisplay(language)
        }
        if lower.contains("retina") {
            return builtInRetinaDisplay(language)
        }
        if lower == "built-in display" || lower == "display" || trimmed.isEmpty {
            return builtInDisplay(language)
        }
        return builtInRetinaDisplay(language)
    }

    private static func builtInRetinaDisplay(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Built-in Retina Display"
        case .ptBR: return "Tela Retina Integrada"
        case .es: return "Pantalla Retina integrada"
        case .sk: return "Vstavaný Retina displej"
        case .de: return "Integriertes Retina-Display"
        case .fr: return "Écran Retina intégré"
        case .it: return "Schermo Retina integrato"
        case .ru: return "Встроенный дисплей Retina"
        case .tr: return "Yerleşik Retina Ekran"
        case .ja: return "内蔵Retinaディスプレイ"
        case .ko: return "내장 Retina 디스플레이"
        case .zhHans: return "内置视网膜屏幕"
        case .zhTW, .zhHK: return "內建 Retina 顯示器"
        case .uk: return "Вбудований дисплей Retina"
        }
    }

    private static func builtInLiquidRetinaDisplay(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Built-in Liquid Retina Display"
        case .ptBR: return "Tela Liquid Retina Integrada"
        case .es: return "Pantalla Liquid Retina integrada"
        case .sk: return "Vstavaný Liquid Retina displej"
        case .de: return "Integriertes Liquid Retina Display"
        case .fr: return "Écran Liquid Retina intégré"
        case .it: return "Schermo Liquid Retina integrato"
        case .ru: return "Встроенный дисплей Liquid Retina"
        case .tr: return "Yerleşik Liquid Retina Ekran"
        case .ja: return "内蔵Liquid Retinaディスプレイ"
        case .ko: return "내장 Liquid Retina 디스플레이"
        case .zhHans: return "内置 Liquid Retina 屏幕"
        case .zhTW, .zhHK: return "內建 Liquid Retina 顯示器"
        case .uk: return "Вбудований дисплей Liquid Retina"
        }
    }

    private static func builtInLiquidRetinaXDRDisplay(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Built-in Liquid Retina XDR Display"
        case .ptBR: return "Tela Liquid Retina XDR Integrada"
        case .es: return "Pantalla Liquid Retina XDR integrada"
        case .sk: return "Vstavaný Liquid Retina XDR displej"
        case .de: return "Integriertes Liquid Retina XDR Display"
        case .fr: return "Écran Liquid Retina XDR intégré"
        case .it: return "Schermo Liquid Retina XDR integrato"
        case .ru: return "Встроенный дисплей Liquid Retina XDR"
        case .tr: return "Yerleşik Liquid Retina XDR Ekran"
        case .ja: return "内蔵Liquid Retina XDRディスプレイ"
        case .ko: return "내장 Liquid Retina XDR 디스플레이"
        case .zhHans: return "内置 Liquid Retina XDR 屏幕"
        case .zhTW, .zhHK: return "內建 Liquid Retina XDR 顯示器"
        case .uk: return "Вбудований дисплей Liquid Retina XDR"
        }
    }

    private static func builtInDisplay(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Built-in Display"
        case .ptBR: return "Tela Integrada"
        case .es: return "Pantalla integrada"
        case .sk: return "Vstavaný displej"
        case .de: return "Integriertes Display"
        case .fr: return "Écran intégré"
        case .it: return "Schermo integrato"
        case .ru: return "Встроенный дисплей"
        case .tr: return "Yerleşik Ekran"
        case .ja: return "内蔵ディスプレイ"
        case .ko: return "내장 디스플레이"
        case .zhHans: return "内置屏幕"
        case .zhTW, .zhHK: return "內建顯示器"
        case .uk: return "Вбудований дисплей"
        }
    }
}
