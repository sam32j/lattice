// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum DataPermissionsPageCopy {
    enum Key: Int { case settings, importDescription, exportDescription, configFileDescription, deviceAccess, systemAudio, openSettings, requestAccess }
    static func text(_ key: Key, _ language: AppLanguage) -> String {
        let values: [String]
        switch language {
        case .enUS: values = ["Settings", "Load settings from a file you exported earlier.",
            "Save your settings to a file. Local data and permissions are not included.",
            "For file-managed setups. Loaded when the file changes.",
            "Device Control and Data Access", "System Audio Recording", "Open System Settings for %@", "Request %@ access"]
        case .ptBR: values = ["Ajustes", "Carregue os ajustes de um arquivo exportado anteriormente.",
            "Salve seus ajustes em um arquivo. Dados locais e permissões não são incluídos.",
            "Para configurações gerenciadas por arquivo. Carregado quando o arquivo muda.",
            "Controle do dispositivo e acesso a dados", "Gravação de áudio do sistema", "Abrir Ajustes do Sistema para %@", "Solicitar acesso a %@"]
        case .es: values = ["Ajustes", "Carga los ajustes de un archivo que hayas exportado antes.",
            "Guarda tus ajustes en un archivo. No se incluyen los datos locales ni los permisos.",
            "Para configuraciones gestionadas mediante archivo. Se carga cuando el archivo cambia.",
            "Control del dispositivo y acceso a datos", "Grabación de audio del sistema", "Abrir Ajustes del Sistema para %@", "Solicitar acceso a %@"]
        case .de: values = ["Einstellungen", "Lade Einstellungen aus einer zuvor exportierten Datei.",
            "Sichere deine Einstellungen in einer Datei. Lokale Daten und Berechtigungen werden nicht eingeschlossen.",
            "Für dateiverwaltete Setups. Wird geladen, wenn sich die Datei ändert.",
            "Gerätesteuerung und Datenzugriff", "Systemaudioaufnahme", "Systemeinstellungen für %@ öffnen", "Zugriff auf %@ anfordern"]
        case .fr: values = ["Réglages", "Chargez les réglages d’un fichier exporté précédemment.",
            "Enregistrez vos réglages dans un fichier. Les données locales et les autorisations ne sont pas incluses.",
            "Pour les configurations gérées par fichier. Chargé lorsque le fichier change.",
            "Contrôle de l’appareil et accès aux données", "Enregistrement audio du système", "Ouvrir les Réglages Système pour %@", "Demander l’accès à %@"]
        case .it: values = ["Impostazioni", "Carica le impostazioni da un file esportato in precedenza.",
            "Salva le impostazioni in un file. Dati locali e permessi non sono inclusi.",
            "Per configurazioni gestite tramite file. Caricato quando il file cambia.",
            "Controllo del dispositivo e accesso a dati", "Registrazione audio di sistema", "Apri Impostazioni di Sistema per %@", "Richiedi accesso a %@"]
        case .ja: values = ["設定", "以前書き出したファイルから設定を読み込みます。",
            "設定をファイルに保存します。ローカルデータとアクセス権は含まれません。",
            "ファイルで管理する環境向け。ファイルが変更されると読み込まれます。",
            "デバイス制御とデータアクセス", "システムオーディオ録音", "%@のシステム設定を開く", "%@へのアクセスを要求"]
        case .ko: values = ["설정", "이전에 내보낸 파일에서 설정을 불러옵니다.",
            "설정을 파일로 저장합니다. 로컬 데이터와 권한은 포함되지 않습니다.",
            "파일로 관리하는 환경용입니다. 파일이 변경되면 불러옵니다.",
            "기기 제어 및 데이터 접근", "시스템 오디오 녹음", "%@ 시스템 설정 열기", "%@ 접근 요청"]
        case .zhHans: values = ["设置", "从之前导出的文件中载入设置。",
            "将设置保存到文件。不包含本地数据和权限。",
            "适用于通过文件管理配置的场景。文件更改后加载。",
            "设备控制与数据访问", "系统音频录制", "打开%@的系统设置", "请求%@访问权限"]
        case .zhTW, .zhHK: values = ["設定", "從之前匯出的檔案載入設定。",
            "將設定儲存為檔案。不包含本機資料與權限。",
            "適用於以檔案管理設定的情境。檔案變更後載入。",
            "裝置控制與資料存取", "系統音訊錄製", "開啟%@的系統設定", "要求%@存取權限"]
        case .ru: values = ["Настройки", "Загрузите настройки из ранее экспортированного файла.",
            "Сохраните настройки в файл. Локальные данные и разрешения не включаются.",
            "Для управления настройками через файл. Загружается при изменении файла.",
            "Управление устройством и доступ к данным", "Запись системного звука", "Открыть Системные настройки для %@", "Запросить доступ к %@"]
        case .uk: values = ["Параметри", "Завантажте налаштування з раніше експортованого файлу.",
            "Збережіть налаштування у файл. Локальні дані та дозволи не включаються.",
            "Для керування налаштуваннями через файл. Завантажується в разі зміни файлу.",
            "Керування пристроєм і доступ до даних", "Запис системного звуку", "Відкрити Системні параметри для %@", "Запросити доступ до %@"]
        case .tr: values = ["Ayarlar", "Daha önce dışa aktardığınız bir dosyadan ayarları yükleyin.",
            "Ayarlarınızı bir dosyaya kaydedin. Yerel veriler ve izinler dahil edilmez.",
            "Dosya tabanlı kurulumlar içindir. Dosya değiştiğinde yüklenir.",
            "Aygıt denetimi ve veri erişimi", "Sistem sesi kaydı", "%@ için Sistem Ayarları’nı aç", "%@ erişimi iste"]
        case .sk: values = ["Nastavenia", "Načítajte nastavenia zo súboru, ktorý ste predtým exportovali.",
            "Uložte svoje nastavenia do súboru. Miestne údaje a povolenia nie sú zahrnuté.",
            "Pre konfigurácie spravované súborom. Načíta sa, keď sa súbor zmení.",
            "Ovládanie zariadenia a prístup k údajom", "Nahrávanie systémového zvuku", "Otvoriť Systémové nastavenia pre %@", "Požiadať o prístup k %@"]
        }
        return values[key.rawValue]
    }
}
