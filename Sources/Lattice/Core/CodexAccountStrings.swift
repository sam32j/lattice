// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The Codex accounts the AI page gives limits cards of their own.
struct CodexAccountStrings {
    let title: String
    let accountName: String
    let renameMenu: String
    let removeFromList: String
    let find: String
    let add: String
    let check: String
    let fallback: String
    let chooseFolder: String
    let invalidFolder: String
    /// On a card whose folder no longer passes the checks above.
    let folderProblem: String
    /// The name the usual `~/.codex` home gets.
    let defaultName: String
    let defaultAccount: String
    let refreshHint: String
    let signIn: String
    let update: String
    let failed: String
    let sheetSubtitle: String
    let noneFound: String
    let off: String
}

extension FeatureStrings {
    static func codexAccounts(_ language: AppLanguage) -> CodexAccountStrings {
        switch language {
        case .enUS: return CodexAccountStrings(
            title: "Codex accounts",
            accountName: "Account name",
            renameMenu: "Rename…", removeFromList: "Remove from List",
            find: "Find local accounts",
            add: "Add folder…",
            check: "Check usage",
            fallback: "With no accounts added, Codex usage comes from its local sessions.",
            chooseFolder: "Choose a Codex folder",
            invalidFolder: "Choose a separate CODEX_HOME folder with config.toml or auth.json in it. The folder must be yours and not writable by others, and auth.json must be private and not a link. Codex may refresh its own sign-in and caches there.",
            folderProblem: "Choose this account’s folder again in Settings.",
            defaultName: "Default",
            defaultAccount: "Default account",
            refreshHint: "Refresh to check this account’s usage.",
            signIn: "Sign in with ChatGPT in this Codex folder.",
            update: "Update Codex to check usage.",
            failed: "Could not check usage. Try again.",
            sheetSubtitle: "Each Codex folder you turn on gets its own usage card.", noneFound: "No Codex folders on this Mac", off: "Off")
        case .ptBR: return CodexAccountStrings(
            title: "Contas do Codex",
            accountName: "Nome da conta",
            renameMenu: "Renomear…", removeFromList: "Remover da lista",
            find: "Buscar contas locais",
            add: "Adicionar pasta…",
            check: "Verificar uso",
            fallback: "Sem contas adicionadas, o uso do Codex vem das sessões locais.",
            chooseFolder: "Escolha uma pasta do Codex",
            invalidFolder: "Escolha uma pasta CODEX_HOME separada com config.toml ou auth.json. A pasta deve ser sua, sem permissão de escrita para outros, e o auth.json deve ser privado e não pode ser um link. O Codex pode atualizar o próprio login e caches nela.",
            folderProblem: "Escolha de novo a pasta desta conta nos Ajustes.",
            defaultName: "Padrão",
            defaultAccount: "Conta padrão",
            refreshHint: "Atualize para verificar o uso desta conta.",
            signIn: "Entre com o ChatGPT nesta pasta do Codex.",
            update: "Atualize o Codex para verificar o uso.",
            failed: "Não foi possível verificar o uso. Tente de novo.",
            sheetSubtitle: "Cada pasta do Codex ativada ganha o próprio cartão de uso.", noneFound: "Nenhuma pasta do Codex neste Mac", off: "Desativada")
        case .tr: return CodexAccountStrings(
            title: "Codex hesapları",
            accountName: "Hesap adı",
            renameMenu: "Yeniden adlandır…", removeFromList: "Listeden kaldır",
            find: "Yerel hesapları bul",
            add: "Klasör ekle…",
            check: "Kullanımı denetle",
            fallback: "Hesap eklenmediğinde Codex kullanımı yerel oturumlarından gelir.",
            chooseFolder: "Bir Codex klasörü seçin",
            invalidFolder: "İçinde config.toml veya auth.json bulunan ayrı bir CODEX_HOME klasörü seçin. Klasör size ait olmalı ve başkaları ona yazamamalı, auth.json da özel olmalı ve bağlantı olmamalıdır. Codex orada kendi oturumunu ve önbelleklerini yenileyebilir.",
            folderProblem: "Bu hesabın klasörünü Ayarlar’da yeniden seçin.",
            defaultName: "Varsayılan",
            defaultAccount: "Varsayılan hesap",
            refreshHint: "Bu hesabın kullanımını denetlemek için yenileyin.",
            signIn: "Bu Codex klasöründe ChatGPT ile oturum açın.",
            update: "Kullanımı denetlemek için Codex’i güncelleyin.",
            failed: "Kullanım denetlenemedi. Yeniden deneyin.",
            sheetSubtitle: "Açtığınız her Codex klasörü kendi kullanım kartını alır.", noneFound: "Bu Mac’te Codex klasörü yok", off: "Kapalı")
        case .ru: return CodexAccountStrings(
            title: "Аккаунты Codex",
            accountName: "Название аккаунта",
            renameMenu: "Переименовать…", removeFromList: "Удалить из списка",
            find: "Найти локальные аккаунты",
            add: "Добавить папку…",
            check: "Проверить использование",
            fallback: "Без добавленных аккаунтов использование Codex берётся из локальных сеансов.",
            chooseFolder: "Выберите папку Codex",
            invalidFolder: "Выберите отдельную папку CODEX_HOME с файлом config.toml или auth.json. Папка должна принадлежать вам и быть защищена от записи другими, а auth.json должен быть закрытым и не быть ссылкой. Codex может обновлять в ней свой вход и кэш.",
            folderProblem: "Выберите папку этого аккаунта заново в настройках.",
            defaultName: "По умолчанию",
            defaultAccount: "Аккаунт по умолчанию",
            refreshHint: "Обновите, чтобы проверить использование этого аккаунта.",
            signIn: "Войдите через ChatGPT в этой папке Codex.",
            update: "Обновите Codex, чтобы проверять использование.",
            failed: "Не удалось проверить использование. Попробуйте ещё раз.",
            sheetSubtitle: "Каждая включённая папка Codex получает свою карточку использования.", noneFound: "Папок Codex на этом Mac нет", off: "Выкл.")
        case .es: return CodexAccountStrings(
            title: "Cuentas de Codex",
            accountName: "Nombre de la cuenta",
            renameMenu: "Renombrar…", removeFromList: "Quitar de la lista",
            find: "Buscar cuentas locales",
            add: "Añadir carpeta…",
            check: "Comprobar uso",
            fallback: "Sin cuentas añadidas, el uso de Codex procede de sus sesiones locales.",
            chooseFolder: "Elige una carpeta de Codex",
            invalidFolder: "Elige una carpeta CODEX_HOME independiente con config.toml o auth.json. La carpeta debe ser tuya y nadie más debe poder escribir en ella, y auth.json debe ser privado y no un enlace. Codex puede renovar ahí su propio inicio de sesión y sus cachés.",
            folderProblem: "Vuelve a elegir la carpeta de esta cuenta en Ajustes.",
            defaultName: "Predeterminada",
            defaultAccount: "Cuenta predeterminada",
            refreshHint: "Actualice para comprobar el uso de esta cuenta.",
            signIn: "Inicia sesión con ChatGPT en esta carpeta de Codex.",
            update: "Actualice Codex para comprobar el uso.",
            failed: "No se pudo comprobar el uso. Inténtelo de nuevo.",
            sheetSubtitle: "Cada carpeta de Codex activada tiene su propia tarjeta de uso.", noneFound: "No hay carpetas de Codex en este Mac", off: "Desactivada")
        case .sk: return CodexAccountStrings(
            title: "Účty Codex",
            accountName: "Názov účtu",
            renameMenu: "Premenovať…", removeFromList: "Odstrániť zo zoznamu",
            find: "Nájsť miestne účty",
            add: "Pridať priečinok…",
            check: "Skontrolovať využitie",
            fallback: "Bez pridaných účtov pochádza využitie Codex z jeho miestnych relácií.",
            chooseFolder: "Vyberte priečinok Codexu",
            invalidFolder: "Vyberte samostatný priečinok CODEX_HOME so súborom config.toml alebo auth.json. Priečinok musí patriť vám a ostatní doň nesmú zapisovať. Súbor auth.json musí byť súkromný a nesmie byť odkazom. Codex v ňom môže obnovovať svoje prihlásenie a vyrovnávacie pamäte.",
            folderProblem: "Vyberte priečinok tohto účtu znova v Nastaveniach.",
            defaultName: "Predvolený",
            defaultAccount: "Predvolený účet",
            refreshHint: "Obnovením skontrolujete využitie tohto účtu.",
            signIn: "Prihláste sa cez ChatGPT v tomto priečinku Codexu.",
            update: "Aktualizujte Codex, aby mohol kontrolovať využitie.",
            failed: "Využitie sa nepodarilo skontrolovať. Skúste to znova.",
            sheetSubtitle: "Každý zapnutý priečinok Codex dostane vlastnú kartu využitia.", noneFound: "Na tomto Macu nie sú priečinky Codex", off: "Vypnuté")
        case .de: return CodexAccountStrings(
            title: "Codex-Konten",
            accountName: "Kontoname",
            renameMenu: "Umbenennen…", removeFromList: "Aus Liste entfernen",
            find: "Lokale Konten suchen",
            add: "Ordner hinzufügen…",
            check: "Nutzung prüfen",
            fallback: "Ohne hinzugefügte Konten stammt die Codex-Nutzung aus den lokalen Sitzungen.",
            chooseFolder: "Codex-Ordner wählen",
            invalidFolder: "Wähle einen separaten CODEX_HOME-Ordner mit config.toml oder auth.json. Der Ordner muss dir gehören und darf für andere nicht beschreibbar sein, und auth.json muss privat und kein Link sein. Codex kann dort seine eigene Anmeldung und Caches erneuern.",
            folderProblem: "Wähle den Ordner dieses Kontos in den Einstellungen erneut.",
            defaultName: "Standard",
            defaultAccount: "Standardkonto",
            refreshHint: "Aktualisieren, um die Nutzung dieses Kontos zu prüfen.",
            signIn: "Melde dich in diesem Codex-Ordner mit ChatGPT an.",
            update: "Aktualisieren Sie Codex, um die Nutzung zu prüfen.",
            failed: "Nutzung konnte nicht geprüft werden. Erneut versuchen.",
            sheetSubtitle: "Jeder aktivierte Codex-Ordner erhält eine eigene Nutzungskarte.", noneFound: "Keine Codex-Ordner auf diesem Mac", off: "Aus")
        case .fr: return CodexAccountStrings(
            title: "Comptes Codex",
            accountName: "Nom du compte",
            renameMenu: "Renommer…", removeFromList: "Retirer de la liste",
            find: "Chercher les comptes locaux",
            add: "Ajouter un dossier…",
            check: "Vérifier l’utilisation",
            fallback: "Sans compte ajouté, l’utilisation de Codex provient de ses sessions locales.",
            chooseFolder: "Choisissez un dossier Codex",
            invalidFolder: "Choisissez un dossier CODEX_HOME distinct contenant config.toml ou auth.json. Le dossier doit vous appartenir et ne pas être modifiable par d’autres, et auth.json doit être privé et ne pas être un lien. Codex peut y renouveler sa propre connexion et ses caches.",
            folderProblem: "Choisissez à nouveau le dossier de ce compte dans les Réglages.",
            defaultName: "Par défaut",
            defaultAccount: "Compte par défaut",
            refreshHint: "Actualisez pour vérifier l’utilisation de ce compte.",
            signIn: "Connectez-vous avec ChatGPT dans ce dossier Codex.",
            update: "Mettez à jour Codex pour vérifier l’utilisation.",
            failed: "Impossible de vérifier l’utilisation. Réessayez.",
            sheetSubtitle: "Chaque dossier Codex activé a sa propre carte d’utilisation.", noneFound: "Aucun dossier Codex sur ce Mac", off: "Désactivé")
        case .it: return CodexAccountStrings(
            title: "Account Codex",
            accountName: "Nome account",
            renameMenu: "Rinomina…", removeFromList: "Rimuovi dall’elenco",
            find: "Trova account locali",
            add: "Aggiungi cartella…",
            check: "Controlla utilizzo",
            fallback: "Senza account aggiunti, l’utilizzo di Codex proviene dalle sessioni locali.",
            chooseFolder: "Scegli una cartella di Codex",
            invalidFolder: "Scegli una cartella CODEX_HOME separata con config.toml o auth.json. La cartella deve essere tua e gli altri non devono poterci scrivere, e auth.json deve essere privato e non un collegamento. Codex può rinnovare lì il proprio accesso e le cache.",
            folderProblem: "Scegli di nuovo la cartella di questo account nelle Impostazioni.",
            defaultName: "Predefinito",
            defaultAccount: "Account predefinito",
            refreshHint: "Aggiorni per controllare l’utilizzo di questo account.",
            signIn: "Accedi con ChatGPT in questa cartella di Codex.",
            update: "Aggiorni Codex per controllare l’utilizzo.",
            failed: "Impossibile controllare l’utilizzo. Riprovi.",
            sheetSubtitle: "Ogni cartella Codex attivata ha la propria scheda di utilizzo.", noneFound: "Nessuna cartella Codex su questo Mac", off: "Disattivata")
        case .ja: return CodexAccountStrings(
            title: "Codexアカウント",
            accountName: "アカウント名",
            renameMenu: "名前を変更…", removeFromList: "リストから削除",
            find: "ローカルのアカウントを検索",
            add: "フォルダを追加…",
            check: "使用状況を確認",
            fallback: "アカウントを追加しない場合、Codexの使用状況はローカルのセッションから取得します。",
            chooseFolder: "Codexのフォルダを選択",
            invalidFolder: "config.tomlまたはauth.jsonを含む別のCODEX_HOMEフォルダを選択してください。フォルダは自分が所有し、他のユーザーが書き込めない必要があります。auth.jsonは非公開で、リンクではない必要があります。Codexはそこで自身のサインイン情報とキャッシュを更新することがあります。",
            folderProblem: "設定でこのアカウントのフォルダを選び直してください。",
            defaultName: "既定",
            defaultAccount: "既定のアカウント",
            refreshHint: "更新してこのアカウントの使用状況を確認します。",
            signIn: "このCodexフォルダでChatGPTにサインインしてください。",
            update: "使用状況を確認するにはCodexをアップデートしてください。",
            failed: "使用状況を確認できませんでした。もう一度お試しください。",
            sheetSubtitle: "オンにしたCodexフォルダごとに使用状況カードが表示されます。", noneFound: "このMacにCodexフォルダがありません", off: "オフ")
        case .ko: return CodexAccountStrings(
            title: "Codex 계정",
            accountName: "계정 이름",
            renameMenu: "이름 변경…", removeFromList: "목록에서 제거",
            find: "로컬 계정 찾기",
            add: "폴더 추가…",
            check: "사용량 확인",
            fallback: "계정을 추가하지 않으면 Codex 사용량은 로컬 세션에서 가져옵니다.",
            chooseFolder: "Codex 폴더 선택",
            invalidFolder: "config.toml 또는 auth.json이 있는 별도의 CODEX_HOME 폴더를 선택하세요. 폴더는 본인 소유여야 하고 다른 사용자가 쓸 수 없어야 하며, auth.json은 비공개 파일이고 링크가 아니어야 합니다. Codex가 그 폴더에서 자체 로그인 정보와 캐시를 갱신할 수 있습니다.",
            folderProblem: "설정에서 이 계정의 폴더를 다시 선택하세요.",
            defaultName: "기본",
            defaultAccount: "기본 계정",
            refreshHint: "새로 고쳐 이 계정의 사용량을 확인하세요.",
            signIn: "이 Codex 폴더에서 ChatGPT로 로그인하세요.",
            update: "사용량을 확인하려면 Codex를 업데이트하세요.",
            failed: "사용량을 확인하지 못했습니다. 다시 시도하세요.",
            sheetSubtitle: "켠 Codex 폴더마다 사용량 카드가 따로 표시됩니다.", noneFound: "이 Mac에 Codex 폴더가 없음", off: "끔")
        case .uk: return CodexAccountStrings(
            title: "Облікові записи Codex",
            accountName: "Назва облікового запису",
            renameMenu: "Перейменувати…", removeFromList: "Вилучити зі списку",
            find: "Знайти локальні облікові записи",
            add: "Додати папку…",
            check: "Перевірити використання",
            fallback: "Без доданих облікових записів використання Codex береться з локальних сеансів.",
            chooseFolder: "Виберіть папку Codex",
            invalidFolder: "Виберіть окрему папку CODEX_HOME з файлом config.toml або auth.json. Папка має належати вам і бути захищеною від запису іншими, а auth.json має бути приватним і не бути посиланням. Codex може оновлювати в ній свій вхід і кеш.",
            folderProblem: "Виберіть папку цього облікового запису ще раз у налаштуваннях.",
            defaultName: "Типовий",
            defaultAccount: "Типовий обліковий запис",
            refreshHint: "Оновіть, щоб перевірити використання цього облікового запису.",
            signIn: "Увійдіть через ChatGPT у цій папці Codex.",
            update: "Оновіть Codex, щоб перевіряти використання.",
            failed: "Не вдалося перевірити використання. Спробуйте ще раз.",
            sheetSubtitle: "Кожна ввімкнена папка Codex отримує власну картку використання.", noneFound: "На цьому Mac немає папок Codex", off: "Вимк.")
        case .zhHans: return CodexAccountStrings(
            title: "Codex 账户",
            accountName: "账户名称",
            renameMenu: "重命名…", removeFromList: "从列表中移除",
            find: "查找本地账户",
            add: "添加文件夹…",
            check: "检查用量",
            fallback: "未添加账户时，Codex 用量来自其本地会话。",
            chooseFolder: "选择 Codex 文件夹",
            invalidFolder: "请选择包含 config.toml 或 auth.json 的独立 CODEX_HOME 文件夹。该文件夹必须归你所有，其他用户不能写入；auth.json 必须是私有文件，且不能是链接。Codex 可能会在其中刷新自己的登录信息和缓存。",
            folderProblem: "请在设置中重新选择此账户的文件夹。",
            defaultName: "默认",
            defaultAccount: "默认账户",
            refreshHint: "刷新以检查此账户的用量。",
            signIn: "请在此 Codex 文件夹中使用 ChatGPT 登录。",
            update: "请更新 Codex 以检查用量。",
            failed: "无法检查用量，请重试。",
            sheetSubtitle: "每个开启的 Codex 文件夹都有自己的用量卡片。", noneFound: "这台 Mac 上没有 Codex 文件夹", off: "关闭")
        case .zhTW: return CodexAccountStrings(
            title: "Codex 帳號",
            accountName: "帳號名稱",
            renameMenu: "重新命名…", removeFromList: "從列表中移除",
            find: "尋找本機帳號",
            add: "加入資料夾…",
            check: "檢查用量",
            fallback: "未加入帳號時，Codex 用量來自其本機工作階段。",
            chooseFolder: "選擇 Codex 資料夾",
            invalidFolder: "請選擇包含 config.toml 或 auth.json 的獨立 CODEX_HOME 資料夾。資料夾必須由你擁有，其他使用者不能寫入；auth.json 必須是私人檔案，且不能是連結。Codex 可能會在其中更新自己的登入資訊和快取。",
            folderProblem: "請在設定中重新選擇此帳號的資料夾。",
            defaultName: "預設",
            defaultAccount: "預設帳號",
            refreshHint: "重新整理以檢查此帳號的用量。",
            signIn: "請在此 Codex 資料夾中使用 ChatGPT 登入。",
            update: "請更新 Codex 以檢查用量。",
            failed: "無法檢查用量，請再試一次。",
            sheetSubtitle: "每個開啟的 Codex 資料夾都有自己的用量卡片。", noneFound: "這部 Mac 上沒有 Codex 資料夾", off: "關閉")
        case .zhHK: return CodexAccountStrings(
            title: "Codex 帳戶",
            accountName: "帳戶名稱",
            renameMenu: "重新命名…", removeFromList: "從列表中移除",
            find: "尋找本機帳戶",
            add: "加入資料夾…",
            check: "檢查用量",
            fallback: "未加入帳戶時，Codex 用量來自其本機工作階段。",
            chooseFolder: "選擇 Codex 資料夾",
            invalidFolder: "請選擇包含 config.toml 或 auth.json 的獨立 CODEX_HOME 資料夾。資料夾必須由你擁有，其他使用者不能寫入；auth.json 必須是私人檔案，而且不能是連結。Codex 可能會在其中更新自己的登入資料及快取。",
            folderProblem: "請在設定中重新選擇此帳戶的資料夾。",
            defaultName: "預設",
            defaultAccount: "預設帳戶",
            refreshHint: "重新整理以檢查此帳戶的用量。",
            signIn: "請在此 Codex 資料夾中使用 ChatGPT 登入。",
            update: "請更新 Codex 以檢查用量。",
            failed: "無法檢查用量，請再試一次。",
            sheetSubtitle: "每個開啟的 Codex 資料夾都有自己的用量卡片。", noneFound: "這部 Mac 上沒有 Codex 資料夾", off: "關閉")
        }
    }
}
