import Foundation
import CoreGraphics

/// "The Harbor Clocktower Mystery" — a starter investigation for new boards.
enum SampleCase {
    static func makeBoard() -> Board {
        let statementVoss = BoardItem(
            content: .paper(PaperContent(
                style: .typewriter,
                stickyColor: .yellow,
                title: "WITNESS STATEMENT\nMrs. Edda Voss, baker",
                body: "Was proofing dough at the window of Voss & Daughter on Quay Street. Heard the harbor clocktower strike THIRTEEN at 11:40 PM on the 14th.\n\nSaw a tall man in a grey peacoat carry a shuttered lantern up the service stairs. He walked with a limp."
            )),
            center: CGPoint(x: -470, y: -170), rotation: -2.2, z: 1, pinColor: .red
        )

        let statementReyes = BoardItem(
            content: .paper(PaperContent(
                style: .typewriter,
                stickyColor: .yellow,
                title: "WITNESS STATEMENT\nTomas Reyes, deckhand",
                body: "Ferry GULL docked late, 11:15 PM. A rowboat with no running lights was tied beneath the tower at Pier 6.\n\nHeard two voices arguing about \"the second key.\" One of them was a woman."
            )),
            center: CGPoint(x: -150, y: 250), rotation: 1.8, z: 2, pinColor: .blue
        )

        let statementPryce = BoardItem(
            content: .paper(PaperContent(
                style: .typewriter,
                stickyColor: .yellow,
                title: "WITNESS STATEMENT\nO. Pryce, night watchman",
                body: "Logbook shows tower door LOCKED at 10:00 PM rounds. Found it standing OPEN at 12:05 AM.\n\nClock hands stopped at 11:52. Oil on the gear-room floor. Spare key missing from the hook."
            )),
            center: CGPoint(x: 560, y: 210), rotation: -1.4, z: 3, pinColor: .green
        )

        let suspectCard = BoardItem(
            content: .paper(PaperContent(
                style: .indexCard,
                stickyColor: .yellow,
                title: "Lionel Hask",
                body: "Clockkeeper's apprentice. Only other person with a key to the gear room. Limps (old dock injury). Missing since the 15th."
            )),
            center: CGPoint(x: 180, y: -250), rotation: 2.4, z: 4, pinColor: .yellow,
            stamp: Stamp(text: "SUSPECT", ink: .red, angle: -14)
        )

        let photoTower = BoardItem(
            content: .photo(PhotoContent(
                imageID: nil, frame: .polaroid, mount: .pushpin,
                caption: "Tower service door", aspect: 1
            )),
            center: CGPoint(x: -150, y: -210), rotation: 2.9, z: 5, pinColor: .purple
        )

        let photoRowboat = BoardItem(
            content: .photo(PhotoContent(
                imageID: nil, frame: .polaroid, mount: .pushpin,
                caption: "Rowboat \"Marguerite\" — Pier 6", aspect: 1
            )),
            center: CGPoint(x: 230, y: 230), rotation: -2.6, z: 6, pinColor: .red
        )

        let hunch = BoardItem(
            content: .paper(PaperContent(
                style: .sticky,
                stickyColor: .yellow,
                title: "Who has the 2nd key?",
                body: "Check the harbormaster's ledger."
            )),
            center: CGPoint(x: 520, y: -240), rotation: -2.8, z: 7, pinColor: .white
        )

        let timeline = BoardItem(
            content: .paper(PaperContent(
                style: .legalPad,
                stickyColor: .yellow,
                title: "Timeline — night of the 14th",
                body: "10:00  door locked (Pryce)\n11:15  GULL docks, rowboat seen\n11:40  clock strikes 13\n11:52  clock stops\n12:05  door found open"
            )),
            center: CGPoint(x: -520, y: 300), rotation: 1.2, z: 8, pinColor: .blue
        )

        let items = [statementVoss, statementReyes, statementPryce, suspectCard, photoTower, photoRowboat, hunch, timeline]
        let connections = [
            Connection(from: statementVoss.id, to: photoTower.id, color: .crimson, tag: "Seen together 11:40 PM"),
            Connection(from: photoTower.id, to: suspectCard.id, color: .crimson),
            Connection(from: suspectCard.id, to: statementPryce.id, color: .crimson, tag: "Spare key missing"),
            Connection(from: statementReyes.id, to: photoRowboat.id, color: .crimson),
        ]

        return Board(
            title: "The Harbor Clocktower Mystery",
            theme: .classicCork,
            items: items,
            connections: connections
        )
    }
}
