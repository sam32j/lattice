// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct FanControlFeatureStrings {
    let title: String
    let hubDescription: String
    let settingsCaption: String
    let fanNameFormat: String
    let rpmFormat: String
    let openSettings: String
    let noFans: String
    let unsupported: String
    let alreadyControlled: String
    let failed: String
    let applyFailed: String
    let controlUnconfirmed: String
    let awaitingSystemControl: String
    let menuBarTitle: String
    let customCurve: String
    let mode: String
    let currentRPMFormat: String
    let targetRPMFormat: String
    let returnToSystem: String
    let temperatureUnavailable: String
    let sensor: String
    let temperature: String
    let fanSpeed: String
    let averageSoC: String
    let hottestSoC: String
    let averageCPU: String
    let hottestCPU: String
    let hottestGPU: String
    let helperUnavailable: String
}

extension FeatureStrings {
    static func fanControl(_ language: AppLanguage) -> FanControlFeatureStrings {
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

extension FanControlFeatureStrings {
    static let enUS = FanControlFeatureStrings(
        title: "Fan Control",
        hubDescription: "Control fans manually or with temperature curves while seeing live and target RPM",
        settingsCaption: "Adds manual fan speeds and temperature curves to the menu bar panel.",
        fanNameFormat: "Fan %d",
        rpmFormat: "%d RPM",
        openSettings: "Open System Settings",
        noFans: "This Mac has no controllable fan.",
        unsupported: "Fan control is not available on this Mac.",
        alreadyControlled: "Another process is controlling the fans. Return it to system control first.",
        failed: "The fans returned to system control because the requested control could not be verified.",
        applyFailed: "The requested fan settings could not be applied. The fans are back under system control.",
        controlUnconfirmed: "Control unconfirmed",
        awaitingSystemControl: "The fan controller has not yet confirmed the return to system control.",
        menuBarTitle: "Fan speed",
        customCurve: "Curve",
        mode: "Control mode",
        currentRPMFormat: "Current %d RPM",
        targetRPMFormat: "Target %d RPM",
        returnToSystem: "Use system control",
        temperatureUnavailable: "The selected temperature sensor stopped responding. Fan control returned to System.",
        sensor: "Temperature sensor",
        temperature: "Temperature",
        fanSpeed: "Fan speed",
        averageSoC: "Average SoC",
        hottestSoC: "Hottest SoC",
        averageCPU: "Average CPU",
        hottestCPU: "Hottest CPU",
        hottestGPU: "Hottest GPU",
        helperUnavailable: "The protected fan controller is unavailable. Allow Lattice in Login Items, then try again."
    )

    static let ptBR = FanControlFeatureStrings(
        title: "Controle das ventoinhas",
        hubDescription: "Controle manual ou por curvas de temperatura, com RPM atual e RPM-alvo",
        settingsCaption: "Adiciona velocidades manuais e curvas de temperatura ao painel.",
        fanNameFormat: "Ventoinha %d",
        rpmFormat: "%d RPM",
        openSettings: "Abrir Ajustes do Sistema",
        noFans: "Este Mac não tem ventoinha controlável.",
        unsupported: "O controle das ventoinhas não está disponível neste Mac.",
        alreadyControlled: "Outro processo está controlando as ventoinhas. Volte ao controle do sistema nele primeiro.",
        failed: "As ventoinhas voltaram ao sistema porque não foi possível confirmar o controle solicitado.",
        applyFailed: "Não foi possível aplicar a configuração das ventoinhas. O sistema voltou a controlá-las.",
        controlUnconfirmed: "Controle não confirmado",
        awaitingSystemControl: "O controlador das ventoinhas ainda não confirmou a devolução do controle ao sistema.",
        menuBarTitle: "Velocidade das ventoinhas",
        customCurve: "Curva",
        mode: "Modo de controle",
        currentRPMFormat: "Atual: %d RPM",
        targetRPMFormat: "Alvo: %d RPM",
        returnToSystem: "Usar controle do sistema",
        temperatureUnavailable: "O sensor de temperatura selecionado parou de responder. O controle voltou ao Sistema.",
        sensor: "Sensor de temperatura",
        temperature: "Temperatura",
        fanSpeed: "Velocidade",
        averageSoC: "Média do SoC",
        hottestSoC: "SoC mais quente",
        averageCPU: "Média da CPU",
        hottestCPU: "CPU mais quente",
        hottestGPU: "GPU mais quente",
        helperUnavailable: "O controlador protegido das ventoinhas não está disponível. Permita o Lattice nos Itens de Início e tente novamente."
    )

    static let tr = FanControlFeatureStrings(
        title: "Fan denetimi",
        hubDescription: "Canlı ve hedef RPM ile fanları elle veya sıcaklık eğrileriyle denetleyin",
        settingsCaption: "Menü çubuğu paneline elle fan hızı ve sıcaklık eğrileri ekler.",
        fanNameFormat: "Fan %d",
        rpmFormat: "%d RPM",
        openSettings: "Sistem Ayarları’nı Aç",
        noFans: "Bu Mac’te denetlenebilir fan yok.",
        unsupported: "Bu Mac’te fan denetimi kullanılamıyor.",
        alreadyControlled: "Fanları başka bir işlem denetliyor. Önce oradan sistem denetimine dönün.",
        failed: "İstenen denetim doğrulanamadığı için fanlar sistem denetimine döndü.",
        applyFailed: "İstenen fan ayarları uygulanamadı. Fanlar yeniden sistem denetiminde.",
        controlUnconfirmed: "Denetim doğrulanmadı",
        awaitingSystemControl: "Fan denetleyicisi, denetimin sisteme geri döndüğünü henüz doğrulamadı.",
        menuBarTitle: "Fan hızı",
        customCurve: "Eğri",
        mode: "Denetim modu",
        currentRPMFormat: "Anlık %d RPM",
        targetRPMFormat: "Hedef %d RPM",
        returnToSystem: "Sistem denetimini kullan",
        temperatureUnavailable: "Seçilen sıcaklık sensörü yanıt vermeyi bıraktı. Fan denetimi Sistem’e döndü.",
        sensor: "Sıcaklık sensörü",
        temperature: "Sıcaklık",
        fanSpeed: "Fan hızı",
        averageSoC: "Ortalama SoC",
        hottestSoC: "En sıcak SoC",
        averageCPU: "Ortalama CPU",
        hottestCPU: "En sıcak CPU",
        hottestGPU: "En sıcak GPU",
        helperUnavailable: "Korumalı fan denetleyicisi kullanılamıyor. Giriş Öğeleri’nde Lattice’e izin verip yeniden deneyin."
    )

    static let ru = FanControlFeatureStrings(
        title: "Управление вентиляторами",
        hubDescription: "Ручное управление и температурные кривые с текущими и целевыми оборотами",
        settingsCaption: "Добавляет на панель ручную скорость и температурные кривые.",
        fanNameFormat: "Вентилятор %d",
        rpmFormat: "%d об/мин",
        openSettings: "Открыть Системные настройки",
        noFans: "На этом Mac нет управляемого вентилятора.",
        unsupported: "Управление вентиляторами недоступно на этом Mac.",
        alreadyControlled: "Вентиляторами управляет другой процесс. Сначала верните там управление системе.",
        failed: "Вентиляторы вернулись под управление системы, потому что запрос не удалось проверить.",
        applyFailed: "Не удалось применить настройки вентиляторов. Система снова управляет вентиляторами.",
        controlUnconfirmed: "Управление не подтверждено",
        awaitingSystemControl: "Контроллер вентиляторов ещё не подтвердил возврат управления системе.",
        menuBarTitle: "Скорость вентилятора",
        customCurve: "Кривая",
        mode: "Режим управления",
        currentRPMFormat: "Сейчас %d об/мин",
        targetRPMFormat: "Цель %d об/мин",
        returnToSystem: "Использовать управление системы",
        temperatureUnavailable: "Выбранный датчик температуры перестал отвечать. Управление возвращено системе.",
        sensor: "Датчик температуры",
        temperature: "Температура",
        fanSpeed: "Скорость",
        averageSoC: "Средняя SoC",
        hottestSoC: "Самая горячая SoC",
        averageCPU: "Средняя CPU",
        hottestCPU: "Самая горячая CPU",
        hottestGPU: "Самая горячая GPU",
        helperUnavailable: "Защищённый контроллер вентиляторов недоступен. Разрешите Lattice в Объектах входа и повторите попытку."
    )

    static let es = FanControlFeatureStrings(
        title: "Control de ventiladores",
        hubDescription: "Control manual o por curvas de temperatura con RPM actuales y objetivo",
        settingsCaption: "Añade velocidades manuales y curvas de temperatura al panel.",
        fanNameFormat: "Ventilador %d",
        rpmFormat: "%d RPM",
        openSettings: "Abrir Ajustes del Sistema",
        noFans: "Este Mac no tiene ningún ventilador controlable.",
        unsupported: "El control de ventiladores no está disponible en este Mac.",
        alreadyControlled: "Otro proceso controla los ventiladores. Devuélvelos primero al control del sistema.",
        failed: "Los ventiladores volvieron al sistema porque no se pudo verificar el control solicitado.",
        applyFailed: "No se pudo aplicar la configuración de los ventiladores. El sistema ha vuelto a controlarlos.",
        controlUnconfirmed: "Control sin confirmar",
        awaitingSystemControl: "El controlador de los ventiladores aún no ha confirmado que el sistema haya recuperado el control.",
        menuBarTitle: "Velocidad de ventiladores",
        customCurve: "Curva",
        mode: "Modo de control",
        currentRPMFormat: "Actual: %d RPM",
        targetRPMFormat: "Objetivo: %d RPM",
        returnToSystem: "Usar control del sistema",
        temperatureUnavailable: "El sensor de temperatura seleccionado dejó de responder. El control volvió al Sistema.",
        sensor: "Sensor de temperatura",
        temperature: "Temperatura",
        fanSpeed: "Velocidad",
        averageSoC: "Promedio del SoC",
        hottestSoC: "SoC más caliente",
        averageCPU: "Promedio de CPU",
        hottestCPU: "CPU más caliente",
        hottestGPU: "GPU más caliente",
        helperUnavailable: "El controlador protegido de los ventiladores no está disponible. Permite Lattice en Ítems de inicio e inténtalo de nuevo."
    )

    static let sk = FanControlFeatureStrings(
        title: "Ovládanie ventilátorov",
        hubDescription: "Ovládajte ventilátory ručne alebo pomocou teplotných kriviek a sledujte aktuálne a cieľové otáčky",
        settingsCaption: "Pridá do panela v lište ručné otáčky ventilátorov a teplotné krivky.",
        fanNameFormat: "Ventilátor %d",
        rpmFormat: "%d ot./min",
        openSettings: "Otvoriť Systémové nastavenia",
        noFans: "Tento Mac nemá ovládateľný ventilátor.",
        unsupported: "Ovládanie ventilátorov nie je na tomto Macu dostupné.",
        alreadyControlled: "Ventilátory ovláda iný proces. Najprv ho vráťte na systémové ovládanie.",
        failed: "Ventilátory sa vrátili na systémové ovládanie, pretože požadované ovládanie sa nepodarilo overiť.",
        applyFailed: "Požadované nastavenia ventilátorov sa nepodarilo použiť. Ventilátory opäť ovláda systém.",
        controlUnconfirmed: "Ovládanie nepotvrdené",
        awaitingSystemControl: "Ovládač ventilátorov zatiaľ nepotvrdil, že systém opäť prevzal ich ovládanie.",
        menuBarTitle: "Otáčky ventilátora",
        customCurve: "Krivka",
        mode: "Režim ovládania",
        currentRPMFormat: "Aktuálne %d ot./min",
        targetRPMFormat: "Cieľ %d ot./min",
        returnToSystem: "Použiť systémové ovládanie",
        temperatureUnavailable: "Vybraný teplotný snímač prestal reagovať. Ovládanie sa vrátilo na Systém.",
        sensor: "Teplotný snímač",
        temperature: "Teplota",
        fanSpeed: "Otáčky ventilátora",
        averageSoC: "Priemer SoC",
        hottestSoC: "Najteplejší SoC",
        averageCPU: "Priemer CPU",
        hottestCPU: "Najteplejší CPU",
        hottestGPU: "Najteplejší GPU",
        helperUnavailable: "Chránený ovládač ventilátorov nie je dostupný. Povoľte Lattice v časti Položky a rozšírenia spúšťané pri prihlásení a skúste to znova."
    )

    static let de = FanControlFeatureStrings(
        title: "Lüftersteuerung",
        hubDescription: "Lüfter manuell oder per Temperaturkurve mit Ist- und Ziel-Drehzahl steuern",
        settingsCaption: "Fügt dem Panel manuelle Drehzahlen und Temperaturkurven hinzu.",
        fanNameFormat: "Lüfter %d",
        rpmFormat: "%d U/min",
        openSettings: "Systemeinstellungen öffnen",
        noFans: "Dieser Mac hat keinen steuerbaren Lüfter.",
        unsupported: "Die Lüftersteuerung ist auf diesem Mac nicht verfügbar.",
        alreadyControlled: "Ein anderer Prozess steuert die Lüfter. Gib sie dort zuerst an das System zurück.",
        failed: "Die Lüfter wurden an das System zurückgegeben, weil die gewünschte Steuerung nicht bestätigt werden konnte.",
        applyFailed: "Die gewünschten Lüftereinstellungen konnten nicht angewendet werden. Das System steuert die Lüfter wieder.",
        controlUnconfirmed: "Steuerung unbestätigt",
        awaitingSystemControl: "Die Lüftersteuerung hat noch nicht bestätigt, dass das System die Steuerung wieder übernommen hat.",
        menuBarTitle: "Lüftergeschwindigkeit",
        customCurve: "Kurve",
        mode: "Steuerungsmodus",
        currentRPMFormat: "Aktuell %d U/min",
        targetRPMFormat: "Ziel %d U/min",
        returnToSystem: "Systemsteuerung verwenden",
        temperatureUnavailable: "Der gewählte Temperatursensor antwortet nicht mehr. Die Steuerung wurde an das System zurückgegeben.",
        sensor: "Temperatursensor",
        temperature: "Temperatur",
        fanSpeed: "Lüftergeschwindigkeit",
        averageSoC: "SoC-Durchschnitt",
        hottestSoC: "Heißester SoC",
        averageCPU: "CPU-Durchschnitt",
        hottestCPU: "Heißeste CPU",
        hottestGPU: "Heißeste GPU",
        helperUnavailable: "Die geschützte Lüftersteuerung ist nicht verfügbar. Erlaube Lattice unter Anmeldeobjekte und versuche es erneut."
    )

    static let fr = FanControlFeatureStrings(
        title: "Contrôle des ventilateurs",
        hubDescription: "Contrôle manuel ou par courbes de température avec vitesses réelle et cible",
        settingsCaption: "Ajoute les vitesses manuelles et les courbes de température au panneau.",
        fanNameFormat: "Ventilateur %d",
        rpmFormat: "%d tr/min",
        openSettings: "Ouvrir Réglages Système",
        noFans: "Ce Mac ne possède aucun ventilateur contrôlable.",
        unsupported: "Le contrôle des ventilateurs n’est pas disponible sur ce Mac.",
        alreadyControlled: "Un autre processus contrôle les ventilateurs. Rendez-les d’abord au système.",
        failed: "Les ventilateurs ont été rendus au système car le contrôle demandé n’a pas pu être vérifié.",
        applyFailed: "Impossible d’appliquer les réglages demandés pour les ventilateurs. Le système en a repris le contrôle.",
        controlUnconfirmed: "Contrôle non confirmé",
        awaitingSystemControl: "Le contrôleur des ventilateurs n’a pas encore confirmé que le système a repris le contrôle.",
        menuBarTitle: "Vitesse des ventilateurs",
        customCurve: "Courbe",
        mode: "Mode de contrôle",
        currentRPMFormat: "Actuelle %d tr/min",
        targetRPMFormat: "Cible %d tr/min",
        returnToSystem: "Utiliser le contrôle du système",
        temperatureUnavailable: "Le capteur de température choisi ne répond plus. Le contrôle a été rendu au Système.",
        sensor: "Capteur de température",
        temperature: "Température",
        fanSpeed: "Vitesse",
        averageSoC: "Moyenne du SoC",
        hottestSoC: "SoC le plus chaud",
        averageCPU: "Moyenne du CPU",
        hottestCPU: "CPU le plus chaud",
        hottestGPU: "GPU le plus chaud",
        helperUnavailable: "Le contrôleur protégé des ventilateurs est indisponible. Autorisez Lattice dans Ouverture, puis réessayez."
    )

    static let it = FanControlFeatureStrings(
        title: "Controllo ventole",
        hubDescription: "Controllo manuale o con curve termiche e RPM attuali e obiettivo",
        settingsCaption: "Aggiunge velocità manuali e curve di temperatura al pannello.",
        fanNameFormat: "Ventola %d",
        rpmFormat: "%d RPM",
        openSettings: "Apri Impostazioni di Sistema",
        noFans: "Questo Mac non ha ventole controllabili.",
        unsupported: "Il controllo ventole non è disponibile su questo Mac.",
        alreadyControlled: "Un altro processo controlla le ventole. Riportale prima al controllo di sistema.",
        failed: "Le ventole sono tornate al sistema perché non è stato possibile verificare il controllo richiesto.",
        applyFailed: "Non è stato possibile applicare le impostazioni richieste per le ventole. Il sistema è tornato a controllarle.",
        controlUnconfirmed: "Controllo non confermato",
        awaitingSystemControl: "Il controller delle ventole non ha ancora confermato il ritorno al controllo di sistema.",
        menuBarTitle: "Velocità ventole",
        customCurve: "Curva",
        mode: "Modalità di controllo",
        currentRPMFormat: "Attuale %d RPM",
        targetRPMFormat: "Obiettivo %d RPM",
        returnToSystem: "Usa controllo di sistema",
        temperatureUnavailable: "Il sensore di temperatura selezionato non risponde più. Il controllo è tornato al Sistema.",
        sensor: "Sensore di temperatura",
        temperature: "Temperatura",
        fanSpeed: "Velocità",
        averageSoC: "Media SoC",
        hottestSoC: "SoC più caldo",
        averageCPU: "Media CPU",
        hottestCPU: "CPU più calda",
        hottestGPU: "GPU più calda",
        helperUnavailable: "Il controller protetto delle ventole non è disponibile. Consenti Lattice negli elementi di login e riprova."
    )

    static let ja = FanControlFeatureStrings(
        title: "ファン制御",
        hubDescription: "現在と目標の回転数を確認しながら手動または温度曲線でファンを制御",
        settingsCaption: "手動の回転数と温度曲線をメニューバーパネルに追加します。",
        fanNameFormat: "ファン%d",
        rpmFormat: "%d RPM",
        openSettings: "システム設定を開く",
        noFans: "このMacには制御可能なファンがありません。",
        unsupported: "このMacではファン制御を利用できません。",
        alreadyControlled: "別のプロセスがファンを制御しています。先にシステム制御へ戻してください。",
        failed: "要求した制御を確認できなかったため、ファンはシステム制御へ戻りました。",
        applyFailed: "指定したファン設定を適用できませんでした。ファンの制御はシステムに戻りました。",
        controlUnconfirmed: "制御状態を未確認",
        awaitingSystemControl: "ファンコントローラは、制御がシステムに戻ったことをまだ確認できていません。",
        menuBarTitle: "ファン速度",
        customCurve: "曲線",
        mode: "制御モード",
        currentRPMFormat: "現在 %d RPM",
        targetRPMFormat: "目標 %d RPM",
        returnToSystem: "システム制御を使用",
        temperatureUnavailable: "選択した温度センサーが応答しなくなりました。システム制御へ戻りました。",
        sensor: "温度センサー",
        temperature: "温度",
        fanSpeed: "ファン速度",
        averageSoC: "SoC平均",
        hottestSoC: "最高SoC",
        averageCPU: "CPU平均",
        hottestCPU: "最高CPU",
        hottestGPU: "最高GPU",
        helperUnavailable: "保護されたファンコントローラを利用できません。ログイン項目でLatticeを許可してから、もう一度お試しください。"
    )

    static let ko = FanControlFeatureStrings(
        title: "팬 제어",
        hubDescription: "현재 및 목표 RPM을 보며 수동 또는 온도 곡선으로 팬 제어",
        settingsCaption: "메뉴 막대 패널에 수동 속도와 온도 곡선을 추가합니다.",
        fanNameFormat: "팬 %d",
        rpmFormat: "%d RPM",
        openSettings: "시스템 설정 열기",
        noFans: "이 Mac에는 제어 가능한 팬이 없습니다.",
        unsupported: "이 Mac에서는 팬 제어를 사용할 수 없습니다.",
        alreadyControlled: "다른 프로세스가 팬을 제어하고 있습니다. 먼저 시스템 제어로 돌려놓으세요.",
        failed: "요청한 제어를 확인할 수 없어 팬이 시스템 제어로 돌아갔습니다.",
        applyFailed: "요청한 팬 설정을 적용할 수 없었습니다. 시스템이 다시 팬을 제어합니다.",
        controlUnconfirmed: "제어 상태 미확인",
        awaitingSystemControl: "팬 컨트롤러가 시스템 제어로 복귀했는지 아직 확인하지 못했습니다.",
        menuBarTitle: "팬 속도",
        customCurve: "곡선",
        mode: "제어 모드",
        currentRPMFormat: "현재 %d RPM",
        targetRPMFormat: "목표 %d RPM",
        returnToSystem: "시스템 제어 사용",
        temperatureUnavailable: "선택한 온도 센서가 응답하지 않습니다. 팬 제어가 시스템으로 돌아갔습니다.",
        sensor: "온도 센서",
        temperature: "온도",
        fanSpeed: "팬 속도",
        averageSoC: "평균 SoC",
        hottestSoC: "가장 뜨거운 SoC",
        averageCPU: "평균 CPU",
        hottestCPU: "가장 뜨거운 CPU",
        hottestGPU: "가장 뜨거운 GPU",
        helperUnavailable: "보호된 팬 컨트롤러를 사용할 수 없습니다. 로그인 항목에서 Lattice를 허용한 다음 다시 시도하세요."
    )

    static let zhHans = FanControlFeatureStrings(
        title: "风扇控制",
        hubDescription: "查看当前和目标转速，并手动或按温度曲线控制风扇",
        settingsCaption: "在菜单栏面板中添加手动转速和温度曲线。",
        fanNameFormat: "风扇%d",
        rpmFormat: "%d RPM",
        openSettings: "打开系统设置",
        noFans: "这台Mac没有可控风扇。",
        unsupported: "这台Mac不支持风扇控制。",
        alreadyControlled: "另一个进程正在控制风扇。请先在那里恢复系统控制。",
        failed: "无法验证请求的控制，风扇已恢复系统控制。",
        applyFailed: "无法应用所选的风扇设置。风扇已恢复系统控制。",
        controlUnconfirmed: "控制状态尚未确认",
        awaitingSystemControl: "风扇控制器尚未确认系统已重新接管风扇。",
        menuBarTitle: "风扇转速",
        customCurve: "曲线",
        mode: "控制模式",
        currentRPMFormat: "当前 %d RPM",
        targetRPMFormat: "目标 %d RPM",
        returnToSystem: "使用系统控制",
        temperatureUnavailable: "所选温度传感器停止响应。风扇控制已恢复系统模式。",
        sensor: "温度传感器",
        temperature: "温度",
        fanSpeed: "风扇速度",
        averageSoC: "SoC平均温度",
        hottestSoC: "SoC最高温度",
        averageCPU: "CPU平均温度",
        hottestCPU: "CPU最高温度",
        hottestGPU: "GPU最高温度",
        helperUnavailable: "受保护的风扇控制器不可用。请在登录项中允许 Lattice，然后重试。"
    )

    static let zhTW = FanControlFeatureStrings(
        title: "風扇控制",
        hubDescription: "查看目前與目標轉速，並手動或依溫度曲線控制風扇",
        settingsCaption: "在選單列面板中加入手動轉速與溫度曲線。",
        fanNameFormat: "風扇%d",
        rpmFormat: "%d RPM",
        openSettings: "打開系統設定",
        noFans: "這台Mac沒有可控制的風扇。",
        unsupported: "這台Mac不支援風扇控制。",
        alreadyControlled: "另一個程序正在控制風扇。請先在那裡恢復系統控制。",
        failed: "無法驗證要求的控制，風扇已恢復系統控制。",
        applyFailed: "無法套用所選的風扇設定。風扇已恢復系統控制。",
        controlUnconfirmed: "控制狀態尚未確認",
        awaitingSystemControl: "風扇控制器尚未確認系統已重新接管風扇。",
        menuBarTitle: "風扇轉速",
        customCurve: "曲線",
        mode: "控制模式",
        currentRPMFormat: "目前 %d RPM",
        targetRPMFormat: "目標 %d RPM",
        returnToSystem: "使用系統控制",
        temperatureUnavailable: "所選溫度感測器停止回應。風扇控制已恢復系統模式。",
        sensor: "溫度感測器",
        temperature: "溫度",
        fanSpeed: "風扇速度",
        averageSoC: "SoC平均溫度",
        hottestSoC: "SoC最高溫度",
        averageCPU: "CPU平均溫度",
        hottestCPU: "CPU最高溫度",
        hottestGPU: "GPU最高溫度",
        helperUnavailable: "受保護的風扇控制器無法使用。請在登入項目中允許 Lattice，然後再試一次。"
    )

    static let zhHK = FanControlFeatureStrings(
        title: "風扇控制",
        hubDescription: "查看目前與目標轉速，並手動或依溫度曲線控制風扇",
        settingsCaption: "在選單列面板中加入手動轉速與溫度曲線。",
        fanNameFormat: "風扇%d",
        rpmFormat: "%d RPM",
        openSettings: "開啟系統設定",
        noFans: "這部Mac沒有可控制的風扇。",
        unsupported: "這部Mac不支援風扇控制。",
        alreadyControlled: "另一個程序正在控制風扇。請先在那裡恢復系統控制。",
        failed: "無法驗證要求的控制，風扇已恢復系統控制。",
        applyFailed: "無法套用所選的風扇設定。風扇已恢復系統控制。",
        controlUnconfirmed: "控制狀態尚未確認",
        awaitingSystemControl: "風扇控制器尚未確認系統已重新接管風扇。",
        menuBarTitle: "風扇轉速",
        customCurve: "曲線",
        mode: "控制模式",
        currentRPMFormat: "目前 %d RPM",
        targetRPMFormat: "目標 %d RPM",
        returnToSystem: "使用系統控制",
        temperatureUnavailable: "所選溫度感測器停止回應。風扇控制已恢復系統模式。",
        sensor: "溫度感測器",
        temperature: "溫度",
        fanSpeed: "風扇速度",
        averageSoC: "SoC平均溫度",
        hottestSoC: "SoC最高溫度",
        averageCPU: "CPU平均溫度",
        hottestCPU: "CPU最高溫度",
        hottestGPU: "GPU最高溫度",
        helperUnavailable: "受保護的風扇控制器無法使用。請在登入項目允許 Lattice，然後再試一次。"
    )
    static let uk = FanControlFeatureStrings(
        title: "Керування вентиляторами",
        hubDescription: "Керуйте вентиляторами вручну або за температурними кривими, бачачи поточні та цільові об/хв",
        settingsCaption: "Додає ручні швидкості вентиляторів та температурні криві до панелі на смузі меню.",
        fanNameFormat: "Вентилятор %d",
        rpmFormat: "%d об/хв",
        openSettings: "Відкрити Системні параметри",
        noFans: "На цьому Mac немає вентилятора, яким можна керувати.",
        unsupported: "Керування вентиляторами недоступне на цьому Mac.",
        alreadyControlled: "Інший процес керує вентиляторами. Спочатку поверніть його під системне керування.",
        failed: "Вентилятори повернулися під системне керування, оскільки запитане керування не вдалося перевірити.",
        applyFailed: "Не вдалося застосувати налаштування вентиляторів. Система знову керує вентиляторами.",
        controlUnconfirmed: "Керування не підтверджено",
        awaitingSystemControl: "Контролер вентиляторів ще не підтвердив повернення керування системі.",
        menuBarTitle: "Швидкість вентилятора",
        customCurve: "Крива",
        mode: "Режим керування",
        currentRPMFormat: "Поточні %d об/хв",
        targetRPMFormat: "Цільові %d об/хв",
        returnToSystem: "Системне керування",
        temperatureUnavailable: "Обраний датчик температури припинив відповідати. Керування вентиляторами повернуто до «Система».",
        sensor: "Датчик температури",
        temperature: "Температура",
        fanSpeed: "Швидкість вентилятора",
        averageSoC: "Середній SoC",
        hottestSoC: "Найгарячіший SoC",
        averageCPU: "Середній CPU",
        hottestCPU: "Найгарячіший CPU",
        hottestGPU: "Найгарячіший GPU",
        helperUnavailable: "Захищений контролер вентиляторів недоступний. Дозвольте Lattice у розділі «Автозапуск» і спробуйте знову."
    )
}
