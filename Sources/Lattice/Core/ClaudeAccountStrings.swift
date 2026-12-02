// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct ClaudeAccountStrings {
    let title: String
    let defaultAccount: String
    let chooseFolder: String
    let invalidFolder: String
    let unknownAccount: String
    let noLimits: String
    let signInHelp: String
    let sheetSubtitle: String
    let notChecked: String
    let multiAccountGuide: String
    let checkingLimits: String
    let syncedViaClaudeCode: String
    let syncedViaClaudeApp: String
    let refreshLimits: String
    let checkFailed: String
    let updateLimits: String
}

extension FeatureStrings {
    static func claudeAccount(_ language: AppLanguage) -> ClaudeAccountStrings {
        switch language {
        case .enUS: return ClaudeAccountStrings(
            title: "Claude account", defaultAccount: "Default account", chooseFolder: "Choose account folder…",
            invalidFolder: "Choose an existing Claude Code profile folder that belongs to you and contains its own .claude.json file. The folder must not be writable by others, and the file must not be a link.",
            unknownAccount: "No account identified in this profile.",
            noLimits: "Claude Code has not returned usage for this account yet.",
            signInHelp: "How to sign in to another Claude account",
            sheetSubtitle: "Choose the Claude Code profile Lattice reads usage from.", notChecked: "Not checked yet", multiAccountGuide: "Use several accounts", checkingLimits: "Checking usage…", syncedViaClaudeCode: "Read from Claude Code", syncedViaClaudeApp: "Read from the Claude app", refreshLimits: "Check again", checkFailed: "Check failed", updateLimits: "Update Usage…")
        case .ptBR: return ClaudeAccountStrings(
            title: "Conta do Claude", defaultAccount: "Conta padrão", chooseFolder: "Escolher pasta da conta…",
            invalidFolder: "Escolha uma pasta de perfil do Claude Code que seja sua e contenha o próprio arquivo .claude.json. A pasta não pode permitir escrita por outros, e o arquivo não pode ser um link.",
            unknownAccount: "Nenhuma conta identificada neste perfil.",
            noLimits: "O Claude Code ainda não retornou o uso desta conta.",
            signInHelp: "Como entrar em outra conta do Claude",
            sheetSubtitle: "Escolha o perfil do Claude Code de onde o Lattice lê o uso.", notChecked: "Ainda não verificado", multiAccountGuide: "Usar várias contas", checkingLimits: "Verificando uso…", syncedViaClaudeCode: "Lido do Claude Code", syncedViaClaudeApp: "Lido do app Claude", refreshLimits: "Verificar de novo", checkFailed: "Falha na verificação", updateLimits: "Atualizar uso…")
        case .tr: return ClaudeAccountStrings(
            title: "Claude hesabı", defaultAccount: "Varsayılan hesap", chooseFolder: "Hesap klasörünü seçin…",
            invalidFolder: "Size ait ve kendi .claude.json dosyasını içeren mevcut bir Claude Code profil klasörü seçin. Başkaları klasöre yazamamalı ve dosya bir bağlantı olmamalıdır.",
            unknownAccount: "Bu profilde hesap tanımlanamadı.", noLimits: "Claude Code bu hesabın kullanımını henüz bildirmedi.",
            signInHelp: "Başka bir Claude hesabında oturum açma",
            sheetSubtitle: "Lattice’in kullanımı okuduğu Claude Code profilini seçin.", notChecked: "Henüz denetlenmedi", multiAccountGuide: "Birden çok hesap kullanma", checkingLimits: "Kullanım denetleniyor…", syncedViaClaudeCode: "Claude Code’dan okundu", syncedViaClaudeApp: "Claude uygulamasından okundu", refreshLimits: "Yeniden denetle", checkFailed: "Denetlenemedi", updateLimits: "Kullanımı güncelle…")
        case .ru: return ClaudeAccountStrings(
            title: "Аккаунт Claude", defaultAccount: "Аккаунт по умолчанию", chooseFolder: "Выбрать папку аккаунта…",
            invalidFolder: "Выберите принадлежащую вам папку профиля Claude Code с собственным файлом .claude.json. Другие пользователи не должны иметь права записи в папку, а файл не должен быть ссылкой.",
            unknownAccount: "В этом профиле аккаунт не определён.", noLimits: "Claude Code ещё не вернул использование этого аккаунта.",
            signInHelp: "Как войти в другой аккаунт Claude",
            sheetSubtitle: "Выберите профиль Claude Code, из которого Lattice берёт данные.", notChecked: "Ещё не проверено", multiAccountGuide: "Несколько аккаунтов", checkingLimits: "Проверка использования…", syncedViaClaudeCode: "Получено из Claude Code", syncedViaClaudeApp: "Получено из приложения Claude", refreshLimits: "Проверить снова", checkFailed: "Не удалось проверить", updateLimits: "Обновить данные…")
        case .es: return ClaudeAccountStrings(
            title: "Cuenta de Claude", defaultAccount: "Cuenta predeterminada", chooseFolder: "Elegir carpeta de la cuenta…",
            invalidFolder: "Elija una carpeta de perfil de Claude Code que le pertenezca y contenga su propio archivo .claude.json. Otros usuarios no deben poder escribir en la carpeta y el archivo no debe ser un enlace.",
            unknownAccount: "No se ha identificado ninguna cuenta en este perfil.", noLimits: "Claude Code aún no ha devuelto el uso de esta cuenta.",
            signInHelp: "Cómo iniciar sesión en otra cuenta de Claude",
            sheetSubtitle: "Elija el perfil de Claude Code del que Lattice lee el uso.", notChecked: "Aún no comprobado", multiAccountGuide: "Usar varias cuentas", checkingLimits: "Comprobando uso…", syncedViaClaudeCode: "Leído de Claude Code", syncedViaClaudeApp: "Leído de la app de Claude", refreshLimits: "Comprobar de nuevo", checkFailed: "Error al comprobar", updateLimits: "Actualizar uso…")
        case .sk: return ClaudeAccountStrings(
            title: "Účet Claude", defaultAccount: "Predvolený účet", chooseFolder: "Vybrať priečinok účtu…",
            invalidFolder: "Vyberte existujúci priečinok profilu Claude Code, ktorý vám patrí a obsahuje vlastný súbor .claude.json. Ostatní do priečinka nesmú zapisovať a súbor nesmie byť odkazom.",
            unknownAccount: "V tomto profile nebol rozpoznaný žiadny účet.", noLimits: "Claude Code zatiaľ nevrátil využitie tohto účtu.",
            signInHelp: "Ako sa prihlásiť do iného účtu Claude",
            sheetSubtitle: "Vyberte profil Claude Code, z ktorého Lattice číta využitie.", notChecked: "Zatiaľ nekontrolované", multiAccountGuide: "Viac účtov", checkingLimits: "Kontroluje sa využitie…", syncedViaClaudeCode: "Načítané z Claude Code", syncedViaClaudeApp: "Načítané z aplikácie Claude", refreshLimits: "Skontrolovať znova", checkFailed: "Kontrola zlyhala", updateLimits: "Aktualizovať využitie…")
        case .de: return ClaudeAccountStrings(
            title: "Claude-Konto", defaultAccount: "Standardkonto", chooseFolder: "Kontoordner auswählen…",
            invalidFolder: "Wählen Sie einen vorhandenen Claude-Code-Profilordner, der Ihnen gehört und eine eigene .claude.json enthält. Andere dürfen nicht in den Ordner schreiben können, und die Datei darf keine Verknüpfung sein.",
            unknownAccount: "In diesem Profil wurde kein Konto erkannt.", noLimits: "Claude Code hat die Nutzung dieses Kontos noch nicht abgerufen.",
            signInHelp: "Bei einem anderen Claude-Konto anmelden",
            sheetSubtitle: "Wählen Sie das Claude-Code-Profil, aus dem Lattice die Nutzung liest.", notChecked: "Noch nicht geprüft", multiAccountGuide: "Mehrere Konten verwenden", checkingLimits: "Nutzung wird geprüft…", syncedViaClaudeCode: "Aus Claude Code gelesen", syncedViaClaudeApp: "Aus der Claude-App gelesen", refreshLimits: "Erneut prüfen", checkFailed: "Prüfung fehlgeschlagen", updateLimits: "Nutzung aktualisieren…")
        case .fr: return ClaudeAccountStrings(
            title: "Compte Claude", defaultAccount: "Compte par défaut", chooseFolder: "Choisir le dossier du compte…",
            invalidFolder: "Choisissez un dossier de profil Claude Code existant qui vous appartient et contient son propre fichier .claude.json. Les autres utilisateurs ne doivent pas pouvoir écrire dans ce dossier et le fichier ne doit pas être un lien.",
            unknownAccount: "Aucun compte identifié dans ce profil.", noLimits: "Claude Code n’a pas encore renvoyé l’utilisation de ce compte.",
            signInHelp: "Comment se connecter à un autre compte Claude",
            sheetSubtitle: "Choisissez le profil Claude Code dont Lattice lit l’usage.", notChecked: "Pas encore vérifié", multiAccountGuide: "Utiliser plusieurs comptes", checkingLimits: "Vérification de l’utilisation…", syncedViaClaudeCode: "Lu dans Claude Code", syncedViaClaudeApp: "Lu dans l’app Claude", refreshLimits: "Vérifier à nouveau", checkFailed: "Échec de la vérification", updateLimits: "Mettre à jour l’usage…")
        case .it: return ClaudeAccountStrings(
            title: "Account Claude", defaultAccount: "Account predefinito", chooseFolder: "Scegli la cartella dell’account…",
            invalidFolder: "Scelga una cartella di profilo Claude Code esistente di sua proprietà, con il proprio file .claude.json. Gli altri utenti non devono poter scrivere nella cartella e il file non deve essere un collegamento.",
            unknownAccount: "Nessun account identificato in questo profilo.", noLimits: "Claude Code non ha ancora restituito l’utilizzo di questo account.",
            signInHelp: "Come accedere a un altro account Claude",
            sheetSubtitle: "Scelga il profilo Claude Code da cui Lattice legge l’utilizzo.", notChecked: "Non ancora controllato", multiAccountGuide: "Usare più account", checkingLimits: "Controllo dell’utilizzo…", syncedViaClaudeCode: "Letto da Claude Code", syncedViaClaudeApp: "Letto dall’app Claude", refreshLimits: "Controlla di nuovo", checkFailed: "Controllo non riuscito", updateLimits: "Aggiorna utilizzo…")
        case .ja: return ClaudeAccountStrings(
            title: "Claudeアカウント", defaultAccount: "デフォルトのアカウント", chooseFolder: "アカウントのフォルダを選択…",
            invalidFolder: "ご自身が所有し、独自の.claude.jsonファイルを含む既存のClaude Codeプロファイルフォルダを選択してください。他のユーザーが書き込めるフォルダや、リンクされたファイルは使用できません。",
            unknownAccount: "このプロファイルのアカウントを確認できません。", noLimits: "Claude Codeはまだこのアカウントの使用状況を返していません。",
            signInHelp: "別のClaudeアカウントにログインする方法",
            sheetSubtitle: "Latticeが使用状況を読み取るClaude Codeのプロファイルを選択します。", notChecked: "未確認", multiAccountGuide: "複数のアカウントを使う", checkingLimits: "使用状況を確認中…", syncedViaClaudeCode: "Claude Codeから取得", syncedViaClaudeApp: "Claudeアプリから取得", refreshLimits: "もう一度確認", checkFailed: "確認に失敗", updateLimits: "使用状況を更新…")
        case .ko: return ClaudeAccountStrings(
            title: "Claude 계정", defaultAccount: "기본 계정", chooseFolder: "계정 폴더 선택…",
            invalidFolder: "본인 소유이며 자체 .claude.json 파일이 있는 기존 Claude Code 프로필 폴더를 선택하세요. 다른 사용자가 폴더에 쓸 수 없어야 하며 파일은 링크가 아니어야 합니다.",
            unknownAccount: "이 프로필에서 계정을 확인할 수 없습니다.", noLimits: "Claude Code가 아직 이 계정의 사용량을 반환하지 않았습니다.",
            signInHelp: "다른 Claude 계정에 로그인하는 방법",
            sheetSubtitle: "Lattice가 사용량을 읽을 Claude Code 프로필을 선택합니다.", notChecked: "아직 확인 안 함", multiAccountGuide: "여러 계정 사용하기", checkingLimits: "사용량 확인 중…", syncedViaClaudeCode: "Claude Code에서 읽음", syncedViaClaudeApp: "Claude 앱에서 읽음", refreshLimits: "다시 확인", checkFailed: "확인 실패", updateLimits: "사용량 업데이트…")
        case .uk: return ClaudeAccountStrings(
            title: "Обліковий запис Claude", defaultAccount: "Типовий обліковий запис", chooseFolder: "Вибрати папку облікового запису…",
            invalidFolder: "Виберіть наявну папку профілю Claude Code, яка належить вам і містить власний файл .claude.json. Інші користувачі не повинні мати права запису в папку, а файл не повинен бути посиланням.",
            unknownAccount: "У цьому профілі обліковий запис не визначено.", noLimits: "Claude Code ще не повернув використання цього облікового запису.",
            signInHelp: "Як увійти до іншого облікового запису Claude",
            sheetSubtitle: "Виберіть профіль Claude Code, з якого Lattice бере дані.", notChecked: "Ще не перевірено", multiAccountGuide: "Кілька облікових записів", checkingLimits: "Перевірка використання…", syncedViaClaudeCode: "Отримано з Claude Code", syncedViaClaudeApp: "Отримано з програми Claude", refreshLimits: "Перевірити знову", checkFailed: "Не вдалося перевірити", updateLimits: "Оновити дані…")
        case .zhHans: return ClaudeAccountStrings(
            title: "Claude 账户", defaultAccount: "默认账户", chooseFolder: "选择账户文件夹…",
            invalidFolder: "请选择属于您且包含独立 .claude.json 文件的现有 Claude Code 配置文件夹。其他用户不能具有该文件夹的写入权限，且该文件不能是链接。",
            unknownAccount: "未能识别此配置中的账户。", noLimits: "Claude Code 尚未返回此账户的用量。",
            signInHelp: "如何登录另一个 Claude 账户",
            sheetSubtitle: "选择 Lattice 读取用量的 Claude Code 配置。", notChecked: "尚未检查", multiAccountGuide: "使用多个账户", checkingLimits: "正在检查用量…", syncedViaClaudeCode: "读取自 Claude Code", syncedViaClaudeApp: "读取自 Claude 应用", refreshLimits: "再次检查", checkFailed: "检查失败", updateLimits: "更新用量…")
        case .zhTW: return ClaudeAccountStrings(
            title: "Claude 帳號", defaultAccount: "預設帳號", chooseFolder: "選擇帳號資料夾…",
            invalidFolder: "請選擇屬於您且包含獨立 .claude.json 檔案的現有 Claude Code 設定檔資料夾。其他使用者不可具有該資料夾的寫入權限，且該檔案不可為連結。",
            unknownAccount: "無法識別此設定檔中的帳號。", noLimits: "Claude Code 尚未傳回此帳號的用量。",
            signInHelp: "如何登入另一個 Claude 帳號",
            sheetSubtitle: "選擇 Lattice 讀取用量的 Claude Code 設定檔。", notChecked: "尚未檢查", multiAccountGuide: "使用多個帳號", checkingLimits: "正在檢查用量…", syncedViaClaudeCode: "讀取自 Claude Code", syncedViaClaudeApp: "讀取自 Claude 應用程式", refreshLimits: "再次檢查", checkFailed: "檢查失敗", updateLimits: "更新用量…")
        case .zhHK: return ClaudeAccountStrings(
            title: "Claude 帳戶", defaultAccount: "預設帳戶", chooseFolder: "選擇帳戶資料夾…",
            invalidFolder: "請選擇屬於您且包含獨立 .claude.json 檔案的現有 Claude Code 設定檔資料夾。其他使用者不可擁有該資料夾的寫入權限，檔案亦不可是連結。",
            unknownAccount: "未能識別此設定檔中的帳戶。", noLimits: "Claude Code 尚未傳回此帳戶的用量。",
            signInHelp: "如何登入另一個 Claude 帳戶",
            sheetSubtitle: "選擇 Lattice 讀取用量的 Claude Code 設定檔。", notChecked: "尚未檢查", multiAccountGuide: "使用多個帳戶", checkingLimits: "正在檢查用量…", syncedViaClaudeCode: "讀取自 Claude Code", syncedViaClaudeApp: "讀取自 Claude 應用程式", refreshLimits: "再次檢查", checkFailed: "檢查失敗", updateLimits: "更新用量…")
        }
    }
}
