//
//  DateFormatter.swift
//  Bounce Companion
//
//  Created by Moose  on 08.03.26.
//
import Foundation

extension DateFormatter {
    static let timeThenShortDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = .current
        f.dateFormat = "HH:mm, dd.MM.yy"         
        return f
    }()
}
