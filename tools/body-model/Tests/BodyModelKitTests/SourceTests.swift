// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import BodyModelKit

struct SourceTests {
    @Test func anObjIsReadByGroup() throws {
        let mesh = try BaseMesh(
            obj: """
                v 0 0 0
                v 1 0 0
                v 1 1 0
                v 0 1 0
                g body
                f 1/1 2/2 3/3 4/4
                g joint-neck
                f 1 2 3
                """)
        #expect(mesh.positions.count == 4)
        #expect(mesh.groups["body"] == [[0, 1, 2, 3]])
        #expect(mesh.vertices(of: "joint-neck") == [0, 1, 2])
    }

    @Test func aFaceOutsideTheVerticesIsRefused() {
        #expect(throws: SourceError.self) {
            try BaseMesh(obj: "v 0 0 0\ng body\nf 1 2 3")
        }
    }

    @Test func targetsAreMixedEqually() throws {
        let a = try Target(text: "# header\n0 1 0 0\n")
        let b = try Target(text: "0 0 1 0\n1 0 0 2\n")
        let mean = Target.mean([a, b])
        #expect(mean.offsets[0] == SIMD3(0.5, 0.5, 0))
        #expect(mean.offsets[1] == SIMD3(0, 0, 1))
    }
}
