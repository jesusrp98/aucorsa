import Foundation
import Testing
@testable import AucorsaKit

struct BonobusCardParserTests {
    @Test func readsTheCardTitleAndBalance() {
        let card = BonobusCardParser.parse("""
            <div class="card-number-title">123456789</div>
            <div class="card-number-content">TARJETA ESTUDIANTE</div>
            <div class="card-number-description">MONEDERO</div>
            <div class="card-real-balance">8.87 €</div>
            """)
        #expect(card == BonobusCard(title: "Tarjeta Estudiante", balance: "8.87 €"))
    }

    @Test func decodesEntitiesInThePublicForm() {
        let card = BonobusCardParser.parse("""
            <input type="hidden" name="card_number_precharge" value="1234567890">
            <div class="card-number-content">TARJETA  ORDINARIA</div>
            <div class="card-real-balance">12.34 &euro;</div>
            """)
        #expect(card == BonobusCard(title: "Tarjeta Ordinaria", balance: "12.34 €"))
    }

    @Test func rejectsAFragmentWithoutBalance() {
        #expect(BonobusCardParser.parse(#"<div class="card-number-content">TARJETA</div>"#) == nil)
        #expect(BonobusCardParser.parse("""
            <div class="card-number-content"></div><div class="card-real-balance"></div>
            """) == nil)
    }

    @Test func readsTheAPIErrorFlag() {
        #expect(AucorsaClient.hasAPIError(true))
        #expect(AucorsaClient.hasAPIError(1))
        #expect(AucorsaClient.hasAPIError("1"))
        #expect(!AucorsaClient.hasAPIError(false))
        #expect(!AucorsaClient.hasAPIError(0))
        #expect(!AucorsaClient.hasAPIError("0"))
        #expect(!AucorsaClient.hasAPIError(nil))
    }
}

struct BonobusSnapshotTests {
    @Test func decodesWhatTheFlutterSyncSends() throws {
        let json = """
            {"version":1,"provider":"aucorsa","id":"0546174400","name":"Tarjeta Joven","balance":"8,87 €",
             "lastUpdated":1796755347000,"movements":[
              {"date":"08-12-2026","time":"09:15","operation":"Validación","amount":"0,80 €","activation":null},
              {"date":"07/12/2026","time":"18:02","operation":"Recarga online","amount":"10,00 €","activation":"pending"},
              {"date":"06-12-2026","time":"10:00","operation":"Transbordo","amount":"0,00 €"}]}
            """
        let snapshot = try #require(BonobusSnapshot.decode(Data(json.utf8)))
        #expect(snapshot.provider == .aucorsa)
        #expect(snapshot.lastUpdatedDate == Date(timeIntervalSince1970: 1_796_755_347))
        let movements = try #require(snapshot.movements)
        #expect(movements.map(\.kind) == [.journey, .topUp, .transfer])
        #expect(movements.map(\.signedAmount) == ["−0,80 €", "+10,00 €", "0,00 €"])
        #expect(movements[1].isPending)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let moment = try #require(movements[1].moment(in: calendar))
        #expect(calendar.dateComponents([.day, .month, .hour, .minute], from: moment)
            == DateComponents(month: 12, day: 7, hour: 18, minute: 2))
    }

    @Test func leavesOutAHistoryThePhoneNeverLoaded() throws {
        let json = #"{"version":1,"provider":"consorcio","id":"12345","name":null,"balance":"3,00 €","lastUpdated":null,"movements":null}"#
        let snapshot = try #require(BonobusSnapshot.decode(Data(json.utf8)))
        #expect(snapshot.movements == nil)
        #expect(snapshot.lastUpdatedDate == nil)
    }

    @Test func rejectsAnUnknownVersion() {
        #expect(BonobusSnapshot.decode(Data(#"{"version":2,"provider":"aucorsa","id":"1"}"#.utf8)) == nil)
    }
}
