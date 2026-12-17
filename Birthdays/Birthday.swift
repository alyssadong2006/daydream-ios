import Foundation

struct Birthday: Identifiable, Codable, Equatable {
    var id: UUID
    var nickname: String
    var month: Int
    var day: Int
    var birthYear: Int?
    var googleEventID: String?
    var googleCalendarID: String?

    init(id: UUID = UUID(), nickname: String, month: Int, day: Int, birthYear: Int? = nil,
         googleEventID: String? = nil, googleCalendarID: String? = nil) {
        self.id = id
        self.nickname = nickname
        self.month = month
        self.day = day
        self.birthYear = birthYear
        self.googleEventID = googleEventID
        self.googleCalendarID = googleCalendarID
    }
}
