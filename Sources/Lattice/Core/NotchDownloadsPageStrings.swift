// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's Downloads page: transfers in progress above what has downloaded.
struct NotchDownloadsPageStrings {
    let inProgress: String
    /// The finished files, under those still arriving.
    let downloaded: String
    let clear: String
    let clearHelp: String
    let openFolder: String
    let removeFromList: String
    let moveToTrash: String
    let noRecent: String
    /// The browser paused it, as its own progress reports.
    let paused: String
    /// A partial file that stopped growing: the folder cannot say why.
    let notGrowing: String
    /// A partial file left behind long enough to count as abandoned.
    let incomplete: String
    let savedJustNow: String
    let savedFormat: String          // + relative time
    let sizeOfTotalFormat: String    // + received, + total
    let timeLeftFormat: String       // + duration
    let noActivityFormat: String     // + duration
    let downloadingOne: String
    let downloadingFew: String
    let downloadingMany: String
    let pausedOne: String
    let pausedFew: String
    let pausedMany: String
}

extension NotchDownloadsPageStrings {
    func downloading(_ count: Int, _ language: AppLanguage) -> String {
        language.counted(count, one: downloadingOne, few: downloadingFew, many: downloadingMany)
    }

    func pausedCount(_ count: Int, _ language: AppLanguage) -> String {
        language.counted(count, one: pausedOne, few: pausedFew, many: pausedMany)
    }
}

extension FeatureStrings {
    static func notchDownloadsPage(_ language: AppLanguage) -> NotchDownloadsPageStrings {
        switch language {
        case .enUS: return NotchDownloadsPageStrings(
            inProgress: "In progress", downloaded: "Downloaded", clear: "Clear",
            clearHelp: "Remove finished downloads from this list. The files stay in the folder.",
            openFolder: "Open Folder in Finder", removeFromList: "Remove from List",
            moveToTrash: "Move Partial File to Trash", noRecent: "No recent downloads",
            paused: "Paused", notGrowing: "Not growing", incomplete: "Incomplete",
            savedJustNow: "Saved just now", savedFormat: "Saved %@", sizeOfTotalFormat: "%1$@ of %2$@",
            timeLeftFormat: "%@ left", noActivityFormat: "no activity for %@",
            downloadingOne: "%d downloading", downloadingFew: "%d downloading", downloadingMany: "%d downloading",
            pausedOne: "%d paused", pausedFew: "%d paused", pausedMany: "%d paused")
        case .ptBR: return NotchDownloadsPageStrings(
            inProgress: "Em andamento", downloaded: "Baixados", clear: "Limpar",
            clearHelp: "Remove da lista os downloads concluídos. Os arquivos continuam na pasta.",
            openFolder: "Abrir pasta no Finder", removeFromList: "Remover da lista",
            moveToTrash: "Mover arquivo parcial para o Lixo", noRecent: "Nenhum download recente",
            paused: "Pausado", notGrowing: "Parado", incomplete: "Incompleto",
            savedJustNow: "Salvo agora mesmo", savedFormat: "Salvo %@", sizeOfTotalFormat: "%1$@ de %2$@",
            timeLeftFormat: "faltam %@", noActivityFormat: "sem atividade há %@",
            downloadingOne: "%d baixando", downloadingFew: "%d baixando", downloadingMany: "%d baixando",
            pausedOne: "%d pausado", pausedFew: "%d pausados", pausedMany: "%d pausados")
        case .tr: return NotchDownloadsPageStrings(
            inProgress: "Devam edenler", downloaded: "İndirilenler", clear: "Temizle",
            clearHelp: "Biten indirmeleri bu listeden kaldırır. Dosyalar klasörde kalır.",
            openFolder: "Klasörü Finder’da Aç", removeFromList: "Listeden Kaldır",
            moveToTrash: "Yarım Dosyayı Çöp Sepetine Taşı", noRecent: "Yakın zamanda indirme yok",
            paused: "Duraklatıldı", notGrowing: "İlerlemiyor", incomplete: "Tamamlanmadı",
            savedJustNow: "Az önce kaydedildi", savedFormat: "%@ kaydedildi", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "%@ kaldı", noActivityFormat: "%@ boyunca hareket yok",
            downloadingOne: "%d indiriliyor", downloadingFew: "%d indiriliyor", downloadingMany: "%d indiriliyor",
            pausedOne: "%d duraklatıldı", pausedFew: "%d duraklatıldı", pausedMany: "%d duraklatıldı")
        case .ru: return NotchDownloadsPageStrings(
            inProgress: "Загружаются", downloaded: "Загружено", clear: "Очистить",
            clearHelp: "Убирает завершённые загрузки из списка. Файлы остаются в папке.",
            openFolder: "Открыть папку в Finder", removeFromList: "Убрать из списка",
            moveToTrash: "Переместить неполный файл в Корзину", noRecent: "Нет недавних загрузок",
            paused: "Пауза", notGrowing: "Не растёт", incomplete: "Не завершено",
            savedJustNow: "Сохранено только что", savedFormat: "Сохранено %@", sizeOfTotalFormat: "%1$@ из %2$@",
            timeLeftFormat: "осталось %@", noActivityFormat: "нет активности %@",
            downloadingOne: "%d загружается", downloadingFew: "%d загружаются", downloadingMany: "%d загружаются",
            pausedOne: "%d на паузе", pausedFew: "%d на паузе", pausedMany: "%d на паузе")
        case .es: return NotchDownloadsPageStrings(
            inProgress: "En curso", downloaded: "Descargados", clear: "Borrar",
            clearHelp: "Quita de la lista las descargas terminadas. Los archivos siguen en la carpeta.",
            openFolder: "Abrir carpeta en el Finder", removeFromList: "Quitar de la lista",
            moveToTrash: "Mover archivo parcial a la papelera", noRecent: "No hay descargas recientes",
            paused: "En pausa", notGrowing: "Detenida", incomplete: "Incompleta",
            savedJustNow: "Guardado ahora mismo", savedFormat: "Guardado %@", sizeOfTotalFormat: "%1$@ de %2$@",
            timeLeftFormat: "quedan %@", noActivityFormat: "sin actividad desde hace %@",
            downloadingOne: "%d descargando", downloadingFew: "%d descargando", downloadingMany: "%d descargando",
            pausedOne: "%d en pausa", pausedFew: "%d en pausa", pausedMany: "%d en pausa")
        case .sk: return NotchDownloadsPageStrings(
            inProgress: "Prebieha", downloaded: "Stiahnuté", clear: "Vymazať",
            clearHelp: "Odstráni dokončené stiahnutia z tohto zoznamu. Súbory zostanú v priečinku.",
            openFolder: "Otvoriť priečinok vo Finderi", removeFromList: "Odstrániť zo zoznamu",
            moveToTrash: "Presunúť neúplný súbor do koša", noRecent: "Žiadne nedávne stiahnutia",
            paused: "Pozastavené", notGrowing: "Nepribúda", incomplete: "Neúplné",
            savedJustNow: "Uložené práve teraz", savedFormat: "Uložené %@", sizeOfTotalFormat: "%1$@ z %2$@",
            timeLeftFormat: "zostáva %@", noActivityFormat: "bez aktivity %@",
            downloadingOne: "%d sa sťahuje", downloadingFew: "%d sa sťahujú", downloadingMany: "%d sa sťahuje",
            pausedOne: "%d pozastavené", pausedFew: "%d pozastavené", pausedMany: "%d pozastavených")
        case .de: return NotchDownloadsPageStrings(
            inProgress: "Laufend", downloaded: "Geladen", clear: "Leeren",
            clearHelp: "Entfernt fertige Downloads aus dieser Liste. Die Dateien bleiben im Ordner.",
            openFolder: "Ordner im Finder öffnen", removeFromList: "Aus Liste entfernen",
            moveToTrash: "Unvollständige Datei in den Papierkorb legen", noRecent: "Keine neuen Downloads",
            paused: "Pausiert", notGrowing: "Wächst nicht", incomplete: "Unvollständig",
            savedJustNow: "Gerade gesichert", savedFormat: "Gesichert %@", sizeOfTotalFormat: "%1$@ von %2$@",
            timeLeftFormat: "noch %@", noActivityFormat: "seit %@ inaktiv",
            downloadingOne: "%d wird geladen", downloadingFew: "%d werden geladen", downloadingMany: "%d werden geladen",
            pausedOne: "%d pausiert", pausedFew: "%d pausiert", pausedMany: "%d pausiert")
        case .fr: return NotchDownloadsPageStrings(
            inProgress: "En cours", downloaded: "Téléchargés", clear: "Effacer",
            clearHelp: "Retire de la liste les téléchargements terminés. Les fichiers restent dans le dossier.",
            openFolder: "Ouvrir le dossier dans le Finder", removeFromList: "Retirer de la liste",
            moveToTrash: "Placer le fichier partiel dans la corbeille", noRecent: "Aucun téléchargement récent",
            paused: "En pause", notGrowing: "À l’arrêt", incomplete: "Incomplet",
            savedJustNow: "Enregistré à l’instant", savedFormat: "Enregistré %@", sizeOfTotalFormat: "%1$@ sur %2$@",
            timeLeftFormat: "%@ restant", noActivityFormat: "aucune activité depuis %@",
            downloadingOne: "%d en cours", downloadingFew: "%d en cours", downloadingMany: "%d en cours",
            pausedOne: "%d en pause", pausedFew: "%d en pause", pausedMany: "%d en pause")
        case .it: return NotchDownloadsPageStrings(
            inProgress: "In corso", downloaded: "Scaricati", clear: "Cancella",
            clearHelp: "Rimuove dall’elenco i download completati. I file restano nella cartella.",
            openFolder: "Apri cartella nel Finder", removeFromList: "Rimuovi dall’elenco",
            moveToTrash: "Sposta il file parziale nel Cestino", noRecent: "Nessun download recente",
            paused: "In pausa", notGrowing: "Fermo", incomplete: "Incompleto",
            savedJustNow: "Salvato ora", savedFormat: "Salvato %@", sizeOfTotalFormat: "%1$@ di %2$@",
            timeLeftFormat: "%@ rimanenti", noActivityFormat: "nessuna attività da %@",
            downloadingOne: "%d in download", downloadingFew: "%d in download", downloadingMany: "%d in download",
            pausedOne: "%d in pausa", pausedFew: "%d in pausa", pausedMany: "%d in pausa")
        case .ja: return NotchDownloadsPageStrings(
            inProgress: "ダウンロード中", downloaded: "ダウンロード済み", clear: "消去",
            clearHelp: "完了したダウンロードをリストから消去します。ファイルはフォルダに残ります。",
            openFolder: "フォルダをFinderで開く", removeFromList: "リストから削除",
            moveToTrash: "未完了のファイルをゴミ箱に入れる", noRecent: "最近のダウンロードはありません",
            paused: "一時停止中", notGrowing: "進んでいません", incomplete: "未完了",
            savedJustNow: "たった今保存", savedFormat: "%@に保存", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "残り%@", noActivityFormat: "%@動きなし",
            downloadingOne: "%d件ダウンロード中", downloadingFew: "%d件ダウンロード中", downloadingMany: "%d件ダウンロード中",
            pausedOne: "%d件一時停止中", pausedFew: "%d件一時停止中", pausedMany: "%d件一時停止中")
        case .ko: return NotchDownloadsPageStrings(
            inProgress: "진행 중", downloaded: "다운로드됨", clear: "지우기",
            clearHelp: "완료된 다운로드를 목록에서 지웁니다. 파일은 폴더에 남습니다.",
            openFolder: "Finder에서 폴더 열기", removeFromList: "목록에서 제거",
            moveToTrash: "미완료 파일을 휴지통으로 이동", noRecent: "최근 다운로드 없음",
            paused: "일시 정지됨", notGrowing: "진행 없음", incomplete: "미완료",
            savedJustNow: "방금 저장됨", savedFormat: "%@ 저장됨", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "%@ 남음", noActivityFormat: "%@ 동안 활동 없음",
            downloadingOne: "%d개 다운로드 중", downloadingFew: "%d개 다운로드 중", downloadingMany: "%d개 다운로드 중",
            pausedOne: "%d개 일시 정지", pausedFew: "%d개 일시 정지", pausedMany: "%d개 일시 정지")
        case .uk: return NotchDownloadsPageStrings(
            inProgress: "Завантажуються", downloaded: "Завантажено", clear: "Очистити",
            clearHelp: "Прибирає завершені завантаження зі списку. Файли залишаються в папці.",
            openFolder: "Відкрити папку у Finder", removeFromList: "Прибрати зі списку",
            moveToTrash: "Перемістити неповний файл до Смітника", noRecent: "Немає нещодавніх завантажень",
            paused: "Пауза", notGrowing: "Не зростає", incomplete: "Не завершено",
            savedJustNow: "Збережено щойно", savedFormat: "Збережено %@", sizeOfTotalFormat: "%1$@ з %2$@",
            timeLeftFormat: "залишилось %@", noActivityFormat: "немає активності %@",
            downloadingOne: "%d завантажується", downloadingFew: "%d завантажуються", downloadingMany: "%d завантажуються",
            pausedOne: "%d на паузі", pausedFew: "%d на паузі", pausedMany: "%d на паузі")
        case .zhHans: return NotchDownloadsPageStrings(
            inProgress: "正在下载", downloaded: "已下载", clear: "清除",
            clearHelp: "从此列表中移除已完成的下载。文件仍保留在文件夹中。",
            openFolder: "在访达中打开文件夹", removeFromList: "从列表中移除",
            moveToTrash: "将不完整的文件移到废纸篓", noRecent: "没有最近的下载",
            paused: "已暂停", notGrowing: "未在增长", incomplete: "未完成",
            savedJustNow: "刚刚存储", savedFormat: "%@存储", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "剩余 %@", noActivityFormat: "%@无活动",
            downloadingOne: "%d 个正在下载", downloadingFew: "%d 个正在下载", downloadingMany: "%d 个正在下载",
            pausedOne: "%d 个已暂停", pausedFew: "%d 个已暂停", pausedMany: "%d 个已暂停")
        case .zhTW: return NotchDownloadsPageStrings(
            inProgress: "正在下載", downloaded: "已下載", clear: "清除",
            clearHelp: "從此列表移除已完成的下載項目。檔案仍保留在檔案夾中。",
            openFolder: "在Finder中打開檔案夾", removeFromList: "從列表中移除",
            moveToTrash: "將未完成的檔案丟到垃圾桶", noRecent: "沒有最近的下載",
            paused: "已暫停", notGrowing: "未在增加", incomplete: "未完成",
            savedJustNow: "剛剛儲存", savedFormat: "%@儲存", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "剩餘 %@", noActivityFormat: "%@無活動",
            downloadingOne: "%d 個正在下載", downloadingFew: "%d 個正在下載", downloadingMany: "%d 個正在下載",
            pausedOne: "%d 個已暫停", pausedFew: "%d 個已暫停", pausedMany: "%d 個已暫停")
        case .zhHK: return NotchDownloadsPageStrings(
            inProgress: "正在下載", downloaded: "已下載", clear: "清除",
            clearHelp: "從此列表移除已完成的下載項目。檔案仍保留在資料夾中。",
            openFolder: "在Finder中打開資料夾", removeFromList: "從列表中移除",
            moveToTrash: "將未完成的檔案移到垃圾桶", noRecent: "沒有最近的下載",
            paused: "已暫停", notGrowing: "未在增加", incomplete: "未完成",
            savedJustNow: "剛剛儲存", savedFormat: "%@儲存", sizeOfTotalFormat: "%1$@ / %2$@",
            timeLeftFormat: "剩餘 %@", noActivityFormat: "%@無活動",
            downloadingOne: "%d 個正在下載", downloadingFew: "%d 個正在下載", downloadingMany: "%d 個正在下載",
            pausedOne: "%d 個已暫停", pausedFew: "%d 個已暫停", pausedMany: "%d 個已暫停")
        }
    }
}
