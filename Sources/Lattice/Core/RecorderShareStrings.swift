// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct RecorderShareStrings {
    let compressing: String
    let uploading: String
    let tooLarge: String
    let failed: String
}

extension FeatureStrings {
    static func recorderShare(_ language: AppLanguage) -> RecorderShareStrings {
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

extension RecorderShareStrings {
    static let enUS = RecorderShareStrings(
        compressing: "Compressing for sharing…",
        uploading: "Uploading securely…",
        tooLarge: "This recording cannot fit under 100 MB without losing too much quality.",
        failed: "The Quick Link could not be created"
    )

    static let ptBR = RecorderShareStrings(
        compressing: "Comprimindo para compartilhar…",
        uploading: "Enviando com segurança…",
        tooLarge: "Esta gravação não cabe em 100 MB sem perder qualidade demais.",
        failed: "Não foi possível criar o link rápido"
    )

    static let tr = RecorderShareStrings(
        compressing: "Paylaşım için sıkıştırılıyor…",
        uploading: "Güvenli şekilde yükleniyor…",
        tooLarge: "Bu kayıt, kaliteden çok fazla ödün vermeden 100 MB altına sığmıyor.",
        failed: "Hızlı bağlantı oluşturulamadı"
    )

    static let ru = RecorderShareStrings(
        compressing: "Сжатие для публикации…",
        uploading: "Безопасная отправка…",
        tooLarge: "Эту запись нельзя уменьшить до 100 МБ без слишком большой потери качества.",
        failed: "Не удалось создать быструю ссылку"
    )

    static let es = RecorderShareStrings(
        compressing: "Comprimiendo para compartir…",
        uploading: "Subiendo de forma segura…",
        tooLarge: "Esta grabación no cabe en 100 MB sin perder demasiada calidad.",
        failed: "No se pudo crear el enlace rápido"
    )

    static let sk = RecorderShareStrings(
        compressing: "Komprimuje sa na zdieľanie…",
        uploading: "Bezpečne sa nahráva…",
        tooLarge: "Toto nahrávanie sa nezmestí pod 100 MB bez príliš veľkej straty kvality.",
        failed: "Rýchly odkaz sa nepodarilo vytvoriť"
    )

    static let de = RecorderShareStrings(
        compressing: "Wird zum Teilen komprimiert…",
        uploading: "Wird sicher hochgeladen…",
        tooLarge: "Diese Aufnahme passt nicht ohne zu großen Qualitätsverlust unter 100 MB.",
        failed: "Der Quick Link konnte nicht erstellt werden"
    )

    static let fr = RecorderShareStrings(
        compressing: "Compression pour le partage…",
        uploading: "Envoi sécurisé…",
        tooLarge: "Cet enregistrement ne peut pas tenir sous 100 Mo sans perdre trop de qualité.",
        failed: "Impossible de créer le lien rapide"
    )

    static let it = RecorderShareStrings(
        compressing: "Compressione per la condivisione…",
        uploading: "Caricamento sicuro…",
        tooLarge: "Questa registrazione non può restare sotto i 100 MB senza perdere troppa qualità.",
        failed: "Impossibile creare il link rapido"
    )

    static let ja = RecorderShareStrings(
        compressing: "共有用に圧縮中…",
        uploading: "安全にアップロード中…",
        tooLarge: "この録画は、品質を大きく落とさずに100 MB未満にできません。",
        failed: "クイックリンクを作成できませんでした"
    )

    static let ko = RecorderShareStrings(
        compressing: "공유용으로 압축 중…",
        uploading: "안전하게 업로드 중…",
        tooLarge: "이 녹화는 품질을 너무 많이 낮추지 않고 100MB 미만으로 만들 수 없습니다.",
        failed: "빠른 링크를 만들 수 없습니다"
    )

    static let zhHans = RecorderShareStrings(
        compressing: "正在压缩以便分享…",
        uploading: "正在安全上传…",
        tooLarge: "这段录制无法在不过度损失画质的情况下压缩到100 MB以内。",
        failed: "无法创建快捷链接"
    )

    static let zhTW = RecorderShareStrings(
        compressing: "正在壓縮以供分享…",
        uploading: "正在安全上傳…",
        tooLarge: "這段錄製無法在不過度損失畫質的情況下壓縮至100 MB以內。",
        failed: "無法建立快速連結"
    )

    static let zhHK = RecorderShareStrings(
        compressing: "正在壓縮以供分享…",
        uploading: "正在安全上載…",
        tooLarge: "這段錄製無法在不過度損失畫質的情況下壓縮至100 MB以內。",
        failed: "無法建立快速連結"
    )
    static let uk = RecorderShareStrings(
        compressing: "Стиснення для поширення…",
        uploading: "Безпечне завантаження…",
        tooLarge: "Цей запис не може уміститися в 100 МБ без зайвої втрати якості.",
        failed: "Не вдалося створити швидке посилання"
    )
}
