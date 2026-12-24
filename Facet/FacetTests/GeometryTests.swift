import Lapidary
import simd
import Testing

/// The stones have to be real solids, or light would leak through the gaps.
struct GeometryTests {
    @Test(arguments: Cut.allCases)
    func everyFacetIsOnTheStone(cut: Cut) {
        let solid = Solid(planes: cut.facets + cut.girdle), present = Set(solid.faces.map(\.plane))
        #expect(cut.facets.indices.allSatisfy(present.contains))
    }

    @Test(arguments: Cut.allCases)
    func cornersLieInTheirFace(cut: Cut) {
        for face in Solid(planes: cut.facets + cut.girdle).faces {
            let plane = (cut.facets + cut.girdle)[face.plane]
            #expect(face.corners.allSatisfy { abs(plane.distance(to: $0)) < 1e-4 })
        }
    }

    @Test(arguments: Cut.allCases)
    func normalsPointOutwards(cut: Cut) {
        let planes = cut.facets + cut.girdle
        // The middle of the stone is behind every face.
        #expect(planes.allSatisfy { $0.distance(to: .zero) < 0 })
        for face in Solid(planes: planes).faces {
            #expect(simd_dot(Self.area(face.corners), planes[face.plane].normal) > 0)
        }
    }

    /// Going round any closed solid, the areas of its faces taken as arrows add up to nothing.
    @Test(arguments: Cut.allCases)
    func solidIsClosed(cut: Cut) {
        let faces = Solid(planes: cut.facets + cut.girdle).faces
        let sum = faces.reduce(SIMD3<Float>.zero) { $0 + Self.area($1.corners) }
        #expect(simd_length(sum) < 2e-3)
    }

    /// Every edge longer than a rounding error is walked once in each direction, by two different faces.
    @Test(arguments: Cut.allCases)
    func everyEdgeIsShared(cut: Cut) {
        let faces = Solid(planes: cut.facets + cut.girdle).faces
        let edges = faces.flatMap { face in face.corners.indices.map { (face.corners[$0], face.corners[($0 + 1) % face.corners.count]) } }
        for (a, b) in edges where simd_distance(a, b) > 0.004 {
            let partners = edges.count { simd_distance($0.0, b) < 0.003 && simd_distance($0.1, a) < 0.003 }
            #expect(partners == 1)
        }
    }

    private static func area(_ corners: [SIMD3<Float>]) -> SIMD3<Float> {
        corners.indices.dropFirst().dropLast().reduce(.zero) {
            $0 + simd_cross(corners[$1] - corners[0], corners[$1 + 1] - corners[0]) / 2
        }
    }
}
