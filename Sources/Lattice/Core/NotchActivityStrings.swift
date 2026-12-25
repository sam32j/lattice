// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct NotchActivityStrings {
    let timer: String
    let timerDescription: String
    let pomodoro: String
    let stopwatch: String
    let focus: String
    let shortBreak: String
    let longBreak: String
    let totalSessions: String
    let longBreakInterval: String
    let pomodoroFinished: String
    let minutes: String
    let start: String
    let resume: String
    let finished: String
    let soundEnabled: String
    let hideTimerCountdown: String
    let cameraUnavailable: String
    let startCamera: String
    let accessories: String
    let accessoryDescription: String
    let connected: String
    let lowBattery: String
    let keepAwakeActivity: String

    func phase(_ phase: NotchTimerPhase) -> String {
        switch phase {
        case .timer: return timer
        case .stopwatch: return stopwatch
        case .focus: return focus
        case .shortBreak: return shortBreak
        case .longBreak: return longBreak
        }
    }
}

extension FeatureStrings {
    static func notchActivities(_ language: AppLanguage) -> NotchActivityStrings {
        switch language {
        case .enUS: return NotchActivityStrings(
            timer: "Timer",
            timerDescription: "Timers, a stopwatch and focused work sessions in the Dynamic Island.",
            pomodoro: "Pomodoro",
            stopwatch: "Stopwatch",
            focus: "Focus",
            shortBreak: "Short break",
            longBreak: "Long break",
            totalSessions: "Total sessions",
            longBreakInterval: "Sessions between long breaks",
            pomodoroFinished: "Pomodoro completed",
            minutes: "Minutes",
            start: "Start",
            resume: "Resume",
            finished: "Time is up",
            soundEnabled: "Play sound when time is up",
            hideTimerCountdown: "Hide timer countdown",
            cameraUnavailable: "The camera could not start. Try opening it again.",
            startCamera: "Open camera",
            accessories: "Bluetooth Devices",
            accessoryDescription: "Show connected accessories and warn once when their battery falls to 20%.",
            connected: "Connected",
            lowBattery: "Low battery",
            keepAwakeActivity: "Show “Keep awake” in the closed island")
        case .ptBR: return NotchActivityStrings(
            timer: "Temporizador",
            timerDescription: "Temporizadores, cronômetro e sessões de foco na Ilha Dinâmica.",
            pomodoro: "Pomodoro",
            stopwatch: "Cronômetro",
            focus: "Foco",
            shortBreak: "Pausa curta",
            longBreak: "Pausa longa",
            totalSessions: "Total de sessões",
            longBreakInterval: "Sessões entre pausas longas",
            pomodoroFinished: "Pomodoro concluído",
            minutes: "Minutos",
            start: "Iniciar",
            resume: "Continuar",
            finished: "Tempo esgotado",
            soundEnabled: "Tocar som ao terminar",
            hideTimerCountdown: "Ocultar contagem do temporizador",
            cameraUnavailable: "Não foi possível iniciar a câmera. Tente abri-la novamente.",
            startCamera: "Abrir câmera",
            accessories: "Status dos acessórios",
            accessoryDescription: "Mostra acessórios conectados e avisa uma vez quando a bateria cai para 20%.",
            connected: "Conectado",
            lowBattery: "Bateria baixa",
            keepAwakeActivity: "Mostrar “Manter acordado” na ilha fechada")
        case .es: return NotchActivityStrings(
            timer: "Temporizador",
            timerDescription: "Temporizadores, cronómetro y sesiones de concentración en la Isla Dinámica.",
            pomodoro: "Pomodoro",
            stopwatch: "Cronómetro",
            focus: "Concentración",
            shortBreak: "Descanso corto",
            longBreak: "Descanso largo",
            totalSessions: "Total de sesiones",
            longBreakInterval: "Sesiones entre descansos largos",
            pomodoroFinished: "Pomodoro completado",
            minutes: "Minutos",
            start: "Iniciar",
            resume: "Continuar",
            finished: "Se acabó el tiempo",
            soundEnabled: "Reproducir sonido al terminar",
            hideTimerCountdown: "Ocultar cuenta atrás del temporizador",
            cameraUnavailable: "No se pudo iniciar la cámara. Intenta abrirla de nuevo.",
            startCamera: "Abrir cámara",
            accessories: "Estado de accesorios",
            accessoryDescription: "Muestra accesorios conectados y avisa una vez cuando la batería baja al 20 %.",
            connected: "Conectado",
            lowBattery: "Batería baja",
            keepAwakeActivity: "Mostrar “Mantener activo” en la isla cerrada")
        case .sk: return NotchActivityStrings(
            timer: "Časovač",
            timerDescription: "Časovače, stopky a sústredené pracovné sedenia v Dynamickom ostrove.",
            pomodoro: "Pomodoro",
            stopwatch: "Stopky",
            focus: "Sústredenie",
            shortBreak: "Krátka prestávka",
            longBreak: "Dlhá prestávka",
            totalSessions: "Celkový počet sedení",
            longBreakInterval: "Sedenia medzi dlhými prestávkami",
            pomodoroFinished: "Pomodoro dokončené",
            minutes: "Minúty",
            start: "Spustiť",
            resume: "Pokračovať",
            finished: "Čas vypršal",
            soundEnabled: "Prehrať zvuk po uplynutí času",
            hideTimerCountdown: "Skryť odpočítavanie časovača",
            cameraUnavailable: "Kameru sa nepodarilo spustiť. Skúste ju otvoriť znova.",
            startCamera: "Otvoriť kameru",
            accessories: "Stav príslušenstva",
            accessoryDescription: "Zobrazí pripojené príslušenstvo a raz upozorní, keď jeho batéria klesne na 20 %.",
            connected: "Pripojené",
            lowBattery: "Slabá batéria",
            keepAwakeActivity: "Zobraziť „Bdelý režim“ v zatvorenom Dynamický ostrov")
        case .de: return NotchActivityStrings(
            timer: "Timer",
            timerDescription: "Timer, Stoppuhr und konzentrierte Arbeitsphasen im Dynamic Island.",
            pomodoro: "Pomodoro",
            stopwatch: "Stoppuhr",
            focus: "Fokus",
            shortBreak: "Kurze Pause",
            longBreak: "Lange Pause",
            totalSessions: "Sitzungen insgesamt",
            longBreakInterval: "Sitzungen zwischen langen Pausen",
            pomodoroFinished: "Pomodoro abgeschlossen",
            minutes: "Minuten",
            start: "Starten",
            resume: "Fortsetzen",
            finished: "Zeit abgelaufen",
            soundEnabled: "Ton nach Ablauf abspielen",
            hideTimerCountdown: "Timer-Countdown ausblenden",
            cameraUnavailable: "Die Kamera konnte nicht starten. Versuche, sie erneut zu öffnen.",
            startCamera: "Kamera öffnen",
            accessories: "Zubehörstatus",
            accessoryDescription: "Zeigt verbundenes Zubehör und warnt einmal, wenn der Batteriestand auf 20 % fällt.",
            connected: "Verbunden",
            lowBattery: "Batterie schwach",
            keepAwakeActivity: "„Wachhalten“ in der geschlossenen Insel zeigen")
        case .fr: return NotchActivityStrings(
            timer: "Minuteur",
            timerDescription: "Des minuteurs, un chronomètre et des séances de concentration dans le Dynamic Island.",
            pomodoro: "Pomodoro",
            stopwatch: "Chronomètre",
            focus: "Concentration",
            shortBreak: "Pause courte",
            longBreak: "Pause longue",
            totalSessions: "Nombre de séances",
            longBreakInterval: "Séances entre les pauses longues",
            pomodoroFinished: "Pomodoro terminé",
            minutes: "Minutes",
            start: "Démarrer",
            resume: "Reprendre",
            finished: "Temps écoulé",
            soundEnabled: "Jouer un son à la fin",
            hideTimerCountdown: "Masquer le compte à rebours",
            cameraUnavailable: "La caméra n’a pas pu démarrer. Essayez de l’ouvrir à nouveau.",
            startCamera: "Ouvrir la caméra",
            accessories: "État des accessoires",
            accessoryDescription: "Affiche les accessoires connectés et avertit une fois quand leur batterie atteint 20 %.",
            connected: "Connecté",
            lowBattery: "Batterie faible",
            keepAwakeActivity: "Afficher «\u{00A0}Garder éveillé\u{00A0}» dans l’île fermée")
        case .it: return NotchActivityStrings(
            timer: "Timer",
            timerDescription: "Timer, cronometro e sessioni di concentrazione nel Dynamic Island.",
            pomodoro: "Pomodoro",
            stopwatch: "Cronometro",
            focus: "Concentrazione",
            shortBreak: "Pausa breve",
            longBreak: "Pausa lunga",
            totalSessions: "Sessioni totali",
            longBreakInterval: "Sessioni tra le pause lunghe",
            pomodoroFinished: "Pomodoro completato",
            minutes: "Minuti",
            start: "Avvia",
            resume: "Riprendi",
            finished: "Tempo scaduto",
            soundEnabled: "Riproduci un suono al termine",
            hideTimerCountdown: "Nascondi conto alla rovescia",
            cameraUnavailable: "Impossibile avviare la fotocamera. Prova ad aprirla di nuovo.",
            startCamera: "Apri fotocamera",
            accessories: "Stato accessori",
            accessoryDescription: "Mostra gli accessori connessi e avvisa una volta quando la batteria scende al 20%.",
            connected: "Connesso",
            lowBattery: "Batteria scarica",
            keepAwakeActivity: "Mostra “Mantieni attivo” nell’isola chiusa")
        case .ru: return NotchActivityStrings(
            timer: "Таймер",
            timerDescription: "Таймеры, секундомер и сеансы сосредоточенной работы в вырезе экрана.",
            pomodoro: "Помодоро",
            stopwatch: "Секундомер",
            focus: "Работа",
            shortBreak: "Короткий перерыв",
            longBreak: "Длинный перерыв",
            totalSessions: "Всего сеансов",
            longBreakInterval: "Сеансов между длинными перерывами",
            pomodoroFinished: "Помодоро завершён",
            minutes: "Минуты",
            start: "Начать",
            resume: "Продолжить",
            finished: "Время вышло",
            soundEnabled: "Звук по окончании",
            hideTimerCountdown: "Скрывать отсчёт таймера",
            cameraUnavailable: "Не удалось запустить камеру. Попробуйте открыть её снова.",
            startCamera: "Открыть камеру",
            accessories: "Статус аксессуаров",
            accessoryDescription: "Показывает подключённые аксессуары и предупреждает один раз при снижении заряда до 20%.",
            connected: "Подключено",
            lowBattery: "Низкий заряд",
            keepAwakeActivity: "Показывать «Не давать Mac уснуть» в закрытом острове")
        case .tr: return NotchActivityStrings(
            timer: "Zamanlayıcı",
            timerDescription: "Çentikte zamanlayıcılar, kronometre ve odaklanma oturumları.",
            pomodoro: "Pomodoro",
            stopwatch: "Kronometre",
            focus: "Odaklanma",
            shortBreak: "Kısa mola",
            longBreak: "Uzun mola",
            totalSessions: "Toplam oturum",
            longBreakInterval: "Uzun molalar arasındaki oturumlar",
            pomodoroFinished: "Pomodoro tamamlandı",
            minutes: "Dakika",
            start: "Başlat",
            resume: "Sürdür",
            finished: "Süre doldu",
            soundEnabled: "Süre dolunca ses çal",
            hideTimerCountdown: "Zamanlayıcı geri sayımını gizle",
            cameraUnavailable: "Kamera başlatılamadı. Yeniden açmayı deneyin.",
            startCamera: "Kamerayı aç",
            accessories: "Aksesuar durumu",
            accessoryDescription: "Bağlı aksesuarları gösterir ve pil %20’ye düştüğünde bir kez uyarır.",
            connected: "Bağlandı",
            lowBattery: "Pil zayıf",
            keepAwakeActivity: "“Uyanık tut” özelliğini kapalı adada göster")
        case .ja: return NotchActivityStrings(
            timer: "タイマー",
            timerDescription: "Dynamic Islandでタイマー、ストップウォッチ、集中セッションを使えます。",
            pomodoro: "ポモドーロ",
            stopwatch: "ストップウォッチ",
            focus: "集中",
            shortBreak: "短い休憩",
            longBreak: "長い休憩",
            totalSessions: "セッションの合計",
            longBreakInterval: "長い休憩までのセッション数",
            pomodoroFinished: "ポモドーロ完了",
            minutes: "分",
            start: "開始",
            resume: "再開",
            finished: "時間になりました",
            soundEnabled: "終了時にサウンドを再生",
            hideTimerCountdown: "タイマーのカウントダウンを非表示",
            cameraUnavailable: "カメラを開始できませんでした。もう一度開いてください。",
            startCamera: "カメラを開く",
            accessories: "アクセサリの状態",
            accessoryDescription: "接続したアクセサリを表示し、バッテリーが20%に低下したときに一度通知します。",
            connected: "接続済み",
            lowBattery: "バッテリー残量低下",
            keepAwakeActivity: "閉じた島に「スリープ防止」を表示")
        case .ko: return NotchActivityStrings(
            timer: "타이머",
            timerDescription: "Dynamic Island에서 타이머, 스톱워치, 집중 세션을 사용하세요.",
            pomodoro: "뽀모도로",
            stopwatch: "스톱워치",
            focus: "집중",
            shortBreak: "짧은 휴식",
            longBreak: "긴 휴식",
            totalSessions: "총 세션 수",
            longBreakInterval: "긴 휴식 사이의 세션 수",
            pomodoroFinished: "뽀모도로 완료",
            minutes: "분",
            start: "시작",
            resume: "계속",
            finished: "시간 종료",
            soundEnabled: "종료 시 소리 재생",
            hideTimerCountdown: "타이머 카운트다운 숨기기",
            cameraUnavailable: "카메라를 시작할 수 없습니다. 다시 열어 보세요.",
            startCamera: "카메라 열기",
            accessories: "액세서리 상태",
            accessoryDescription: "연결된 액세서리를 표시하고 배터리가 20%로 떨어지면 한 번 알립니다.",
            connected: "연결됨",
            lowBattery: "배터리 부족",
            keepAwakeActivity: "닫힌 섬에 절전 방지 표시")
        case .zhHans: return NotchActivityStrings(
            timer: "计时器",
            timerDescription: "在灵动岛中使用计时器、秒表和专注时段。",
            pomodoro: "番茄钟",
            stopwatch: "秒表",
            focus: "专注",
            shortBreak: "短休息",
            longBreak: "长休息",
            totalSessions: "总专注次数",
            longBreakInterval: "长休息间隔次数",
            pomodoroFinished: "番茄钟已完成",
            minutes: "分钟",
            start: "开始",
            resume: "继续",
            finished: "时间到",
            soundEnabled: "结束时播放声音",
            hideTimerCountdown: "隐藏计时器倒计时",
            cameraUnavailable: "无法启动摄像头，请尝试重新打开。",
            startCamera: "打开摄像头",
            accessories: "配件状态",
            accessoryDescription: "显示已连接的配件，并在电量降至20%时提醒一次。",
            connected: "已连接",
            lowBattery: "电量低",
            keepAwakeActivity: "在收起的岛中显示“保持唤醒”")
        case .zhTW: return NotchActivityStrings(
            timer: "計時器",
            timerDescription: "在動態島中使用計時器、碼錶與專注時段。",
            pomodoro: "番茄鐘",
            stopwatch: "碼錶",
            focus: "專注",
            shortBreak: "短休息",
            longBreak: "長休息",
            totalSessions: "總專注次數",
            longBreakInterval: "長休息間隔次數",
            pomodoroFinished: "番茄鐘已完成",
            minutes: "分鐘",
            start: "開始",
            resume: "繼續",
            finished: "時間到",
            soundEnabled: "結束時播放聲音",
            hideTimerCountdown: "隱藏計時器倒數",
            cameraUnavailable: "無法啟動相機，請嘗試重新打開。",
            startCamera: "打開相機",
            accessories: "配件狀態",
            accessoryDescription: "顯示已連接的配件，並在電量降至20%時提醒一次。",
            connected: "已連接",
            lowBattery: "電量不足",
            keepAwakeActivity: "在收合的島中顯示「保持喚醒」")
        case .zhHK: return NotchActivityStrings(
            timer: "計時器",
            timerDescription: "在動態島中使用計時器、秒錶和專注時段。",
            pomodoro: "番茄鐘",
            stopwatch: "秒錶",
            focus: "專注",
            shortBreak: "短休息",
            longBreak: "長休息",
            totalSessions: "總專注次數",
            longBreakInterval: "長休息間隔次數",
            pomodoroFinished: "番茄鐘已完成",
            minutes: "分鐘",
            start: "開始",
            resume: "繼續",
            finished: "時間到",
            soundEnabled: "結束時播放聲音",
            hideTimerCountdown: "隱藏計時器倒數",
            cameraUnavailable: "無法啟動相機，請嘗試重新開啟。",
            startCamera: "開啟相機",
            accessories: "配件狀態",
            accessoryDescription: "顯示已連接的配件，並在電量降至20%時提示一次。",
            connected: "已連接",
            lowBattery: "電量不足",
            keepAwakeActivity: "在收合的島中顯示「保持喚醒」")
        case .uk: return NotchActivityStrings(
            timer: "Таймер",
            timerDescription: "Таймери, секундомір і сеанси зосередженої роботи у Динамічному острові.",
            pomodoro: "Помодоро",
            stopwatch: "Секундомір",
            focus: "Зосередженість",
            shortBreak: "Коротка перерва",
            longBreak: "Довга перерва",
            totalSessions: "Усього сеансів",
            longBreakInterval: "Сеансів між довгими перервами",
            pomodoroFinished: "Помодоро завершено",
            minutes: "Хвилини",
            start: "Почати",
            resume: "Продовжити",
            finished: "Час вийшов",
            soundEnabled: "Відтворювати звук після завершення",
            hideTimerCountdown: "Приховувати відлік таймера",
            cameraUnavailable: "Не вдалося запустити камеру. Спробуйте відкрити її знову.",
            startCamera: "Відкрити камеру",
            accessories: "Стан аксесуарів",
            accessoryDescription: "Показує підключені аксесуари та один раз попереджає, коли їхній заряд падає до 20%.",
            connected: "Підключено",
            lowBattery: "Низький заряд",
            keepAwakeActivity: "Показувати «Не давати Mac заснути» в закритому острівці")
        }
    }
}

// Labels introduced by the compact timer redesign. Keep them separate from
// the older activity strings so every supported language has the same UI fields.
struct NotchTimerUIStrings {
    let done: String
    let stop: String
    let focusAndBreaks: String
    let longEvery: String
    let sessions: String
    let off: String
    let ready: String
    let paused: String
    let running: String
    let modePicker: String
    let sessionUnit: String
    let breakUnit: String
}

extension FeatureStrings {
    static func notchTimerUI(_ language: AppLanguage) -> NotchTimerUIStrings {
        switch language {
        case .enUS:
            return NotchTimerUIStrings(
                done: "Done",
                stop: "Stop",
                focusAndBreaks: "Focus & breaks",
                longEvery: "Long every",
                sessions: "Sessions",
                off: "Off",
                ready: "Ready",
                paused: "Paused",
                running: "Running",
                modePicker: "Timer mode",
                sessionUnit: "sessions",
                breakUnit: "breaks")
        case .ptBR:
            return NotchTimerUIStrings(
                done: "Concluído",
                stop: "Parar",
                focusAndBreaks: "Foco e pausas",
                longEvery: "Longa a cada",
                sessions: "Sessões",
                off: "Desativado",
                ready: "Pronto",
                paused: "Pausado",
                running: "Em andamento",
                modePicker: "Modo do temporizador",
                sessionUnit: "sessões",
                breakUnit: "pausas")
        case .es:
            return NotchTimerUIStrings(
                done: "Listo",
                stop: "Detener",
                focusAndBreaks: "Concentración y descansos",
                longEvery: "Larga cada",
                sessions: "Sesiones",
                off: "Desactivado",
                ready: "Listo",
                paused: "Pausado",
                running: "En curso",
                modePicker: "Modo del temporizador",
                sessionUnit: "sesiones",
                breakUnit: "descansos")
        case .sk:
            return NotchTimerUIStrings(
                done: "Hotovo",
                stop: "Zastaviť",
                focusAndBreaks: "Sústredenie a prestávky",
                longEvery: "Dlhá po",
                sessions: "Relácie",
                off: "Vypnuté",
                ready: "Pripravené",
                paused: "Pozastavené",
                running: "Prebieha",
                modePicker: "Režim časovača",
                sessionUnit: "relácií",
                breakUnit: "prestávky")
        case .de:
            return NotchTimerUIStrings(
                done: "Fertig",
                stop: "Stopp",
                focusAndBreaks: "Fokus und Pausen",
                longEvery: "Lange nach",
                sessions: "Sitzungen",
                off: "Aus",
                ready: "Bereit",
                paused: "Pausiert",
                running: "Läuft",
                modePicker: "Timer-Modus",
                sessionUnit: "Sitzungen",
                breakUnit: "Pausen")
        case .fr:
            return NotchTimerUIStrings(
                done: "Terminé",
                stop: "Arrêter",
                focusAndBreaks: "Concentration et pauses",
                longEvery: "Longue après",
                sessions: "Sessions",
                off: "Désactivé",
                ready: "Prêt",
                paused: "En pause",
                running: "En cours",
                modePicker: "Mode minuteur",
                sessionUnit: "sessions",
                breakUnit: "pauses")
        case .it:
            return NotchTimerUIStrings(
                done: "Fine",
                stop: "Interrompi",
                focusAndBreaks: "Concentrazione e pause",
                longEvery: "Lunga ogni",
                sessions: "Sessioni",
                off: "Disattivato",
                ready: "Pronto",
                paused: "In pausa",
                running: "In corso",
                modePicker: "Modalità timer",
                sessionUnit: "sessioni",
                breakUnit: "pause")
        case .ru:
            return NotchTimerUIStrings(
                done: "Готово",
                stop: "Остановить",
                focusAndBreaks: "Фокус и перерывы",
                longEvery: "Длинный через",
                sessions: "Сеансы",
                off: "Выкл.",
                ready: "Готово",
                paused: "Пауза",
                running: "Идёт",
                modePicker: "Режим таймера",
                sessionUnit: "сеансов",
                breakUnit: "перерывов")
        case .tr:
            return NotchTimerUIStrings(
                done: "Bitti",
                stop: "Durdur",
                focusAndBreaks: "Odaklanma ve molalar",
                longEvery: "Uzun mola aralığı",
                sessions: "Oturumlar",
                off: "Kapalı",
                ready: "Hazır",
                paused: "Duraklatıldı",
                running: "Çalışıyor",
                modePicker: "Zamanlayıcı modu",
                sessionUnit: "oturum",
                breakUnit: "mola")
        case .ja:
            return NotchTimerUIStrings(
                done: "完了",
                stop: "停止",
                focusAndBreaks: "集中と休憩",
                longEvery: "長い休憩の間隔",
                sessions: "セッション",
                off: "オフ",
                ready: "準備完了",
                paused: "一時停止中",
                running: "実行中",
                modePicker: "タイマーモード",
                sessionUnit: "セッション",
                breakUnit: "休憩")
        case .ko:
            return NotchTimerUIStrings(
                done: "완료",
                stop: "중지",
                focusAndBreaks: "집중 및 휴식",
                longEvery: "긴 휴식 간격",
                sessions: "세션",
                off: "끔",
                ready: "준비됨",
                paused: "일시 정지됨",
                running: "진행 중",
                modePicker: "타이머 모드",
                sessionUnit: "세션",
                breakUnit: "휴식")
        case .zhHans:
            return NotchTimerUIStrings(
                done: "完成",
                stop: "停止",
                focusAndBreaks: "专注与休息",
                longEvery: "长休息间隔",
                sessions: "专注次数",
                off: "关闭",
                ready: "就绪",
                paused: "已暂停",
                running: "进行中",
                modePicker: "计时器模式",
                sessionUnit: "次专注",
                breakUnit: "次休息")
        case .zhTW:
            return NotchTimerUIStrings(
                done: "完成",
                stop: "停止",
                focusAndBreaks: "專注與休息",
                longEvery: "長休息間隔",
                sessions: "專注次數",
                off: "關閉",
                ready: "就緒",
                paused: "已暫停",
                running: "進行中",
                modePicker: "計時器模式",
                sessionUnit: "次專注",
                breakUnit: "次休息")
        case .zhHK:
            return NotchTimerUIStrings(
                done: "完成",
                stop: "停止",
                focusAndBreaks: "專注與休息",
                longEvery: "長休息間隔",
                sessions: "專注次數",
                off: "關閉",
                ready: "就緒",
                paused: "已暫停",
                running: "進行中",
                modePicker: "計時器模式",
                sessionUnit: "次專注",
                breakUnit: "次休息")
        case .uk:
            return NotchTimerUIStrings(
                done: "Готово",
                stop: "Зупинити",
                focusAndBreaks: "Зосередження й перерви",
                longEvery: "Довга через",
                sessions: "Сеанси",
                off: "Вимк.",
                ready: "Готово",
                paused: "Призупинено",
                running: "Виконується",
                modePicker: "Режим таймера",
                sessionUnit: "сеансів",
                breakUnit: "перерв")
        }
    }
}

/// The closed island's right-click menu in click-to-open mode.
enum NotchActivityMenuStrings {
    static func attach(to title: String, language: AppLanguage) -> String {
        switch language {
        case .enUS: "Attach to \(title)"
        case .ptBR: "Anexar a \(title)"
        case .tr: "\(title) Öğesine Ekle"
        case .ru: "Прикрепить к «\(title)»"
        case .es: "Acoplar a \(title)"
        case .sk: "Pripojiť k \(title)"
        case .de: "An \(title) anheften"
        case .fr: "Attacher à \(title)"
        case .it: "Collega a \(title)"
        case .ja: "\(title)に追加"
        case .ko: "\(title)에 연결"
        case .zhHans: "附加到\(title)"
        case .zhTW: "附加到\(title)"
        case .zhHK: "附加到\(title)"
        case .uk: "Прикріпити до «\(title)»"
        }
    }

    /// On the companion's row: leaves the chosen activity alone.
    static func detach(from title: String, language: AppLanguage) -> String {
        switch language {
        case .enUS: "Detach from \(title)"
        case .ptBR: "Desanexar de \(title)"
        case .tr: "\(title) Yanından Ayır"
        case .ru: "Открепить от \(title)"
        case .es: "Desacoplar de \(title)"
        case .sk: "Odpojiť od \(title)"
        case .de: "Von \(title) trennen"
        case .fr: "Détacher de \(title)"
        case .it: "Separa da \(title)"
        case .ja: "\(title)から切り離す"
        case .ko: "\(title)에서 분리"
        case .zhHans: "取消与\(title)并排"
        case .zhTW: "取消與\(title)並排"
        case .zhHK: "取消與\(title)並排"
        case .uk: "Відкріпити від \(title)"
        }
    }

    /// On the chosen activity's row: removes the companion beside it.
    static func detach(_ title: String, language: AppLanguage) -> String {
        switch language {
        case .enUS: "Detach \(title)"
        case .ptBR: "Desanexar \(title)"
        case .tr: "\(title) Öğesini Ayır"
        case .ru: "Открепить «\(title)»"
        case .es: "Desacoplar \(title)"
        case .sk: "Odpojiť \(title)"
        case .de: "\(title) trennen"
        case .fr: "Détacher \(title)"
        case .it: "Separa \(title)"
        case .ja: "\(title)を切り離す"
        case .ko: "\(title) 분리"
        case .zhHans: "取消并排\(title)"
        case .zhTW: "取消並排\(title)"
        case .zhHK: "取消並排\(title)"
        case .uk: "Відкріпити «\(title)»"
        }
    }

    static func showAlone(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: "Show Alone"
        case .ptBR: "Mostrar Sozinho"
        case .tr: "Tek Başına Göster"
        case .ru: "Показать отдельно"
        case .es: "Mostrar solo"
        case .sk: "Zobraziť samostatne"
        case .de: "Allein anzeigen"
        case .fr: "Afficher seul"
        case .it: "Mostra da solo"
        case .ja: "単独で表示"
        case .ko: "단독으로 표시"
        case .zhHans: "单独显示"
        case .zhTW: "單獨顯示"
        case .zhHK: "單獨顯示"
        case .uk: "Показати окремо"
        }
    }

    static func hide(_ language: AppLanguage) -> String {
        switch language {
        case .enUS: "Hide Live Activity"
        case .ptBR: "Ocultar Atividade ao Vivo"
        case .tr: "Canlı Etkinliği Gizle"
        case .ru: "Скрыть Live-активность"
        case .es: "Ocultar actividad en vivo"
        case .sk: "Skryť živú aktivitu"
        case .de: "Live-Aktivität ausblenden"
        case .fr: "Masquer l’activité en direct"
        case .it: "Nascondi Attività Live"
        case .ja: "ライブアクティビティを非表示"
        case .ko: "실시간 현황 가리기"
        case .zhHans: "隐藏实时活动"
        case .zhTW: "隱藏即時動態"
        case .zhHK: "隱藏即時動態"
        case .uk: "Сховати Live-активність"
        }
    }
}
