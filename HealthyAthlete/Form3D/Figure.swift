import SceneKit
import simd

/// The 3D body: about 1.8 tall, feet at 0, facing +z. Its shape and muscles come from `Figure.bin`,
/// which tools/form3d makes. Muscles go by the names in `muscles` ("chest", "frontDelts"…).
final class Figure {
    struct Bone: Decodable {
        let name: String
        /// -1 = none
        let parent: Int
        let rest: [Float]
    }

    /// Where the hips are and how each bone is turned, relative to its parent.
    struct Pose {
        var root: SIMD3<Float>
        var turns: [simd_quatf]
    }

    private struct Info: Decodable {
        struct Stand: Decodable { let root: [Float]; let turns: [[Float]] }
        let muscles: [String]
        let bones: [Bone]
        let stand: Stand
    }

    /// What every figure shares: read once.
    private struct Mesh {
        let info: Info
        let points: [SIMD3<Float>]
        let triangles: [UInt16]
        let sources: [SCNGeometrySource]
        let element: SCNGeometryElement
        let boneIndices: SCNGeometrySource
        let boneWeights: SCNGeometrySource
        /// Three per point; 255 = none.
        let muscles: [UInt8]
        let shares: [UInt8]
        let shorts: [UInt8]
    }

    private static let mesh: Mesh? = load()
    static var isAvailable: Bool { mesh != nil }
    static var boneCount: Int { mesh?.info.bones.count ?? 0 }
    static var muscles: [String] { mesh?.info.muscles ?? [] }
    /// Standing relaxed, arms a little away from the body.
    static var standing: Pose? {
        mesh.map { Pose(root: SIMD3($0.info.stand.root), turns: $0.info.stand.turns.map { simd_quatf(vector: SIMD4($0)) }) }
    }

    let node = SCNNode()
    private let mesh: Mesh
    private let bones: [SCNNode]
    private let skin = SCNNode()
    let material = SCNMaterial()

    init?() {
        guard let mesh = Self.mesh else { return nil }
        self.mesh = mesh
        bones = mesh.info.bones.map { bone in
            let node = SCNNode()
            node.name = bone.name
            return node
        }
        for (bone, node) in zip(mesh.info.bones, bones) {
            let rest = SIMD3<Float>(bone.rest)
            if bone.parent < 0 {
                node.simdPosition = rest
                self.node.addChildNode(node)
            } else {
                node.simdPosition = rest - SIMD3(mesh.info.bones[bone.parent].rest)
                bones[bone.parent].addChildNode(node)
            }
        }
        material.lightingModel = .blinn
        material.diffuse.contents = UIColor.white
        material.specular.contents = UIColor(white: 0.2, alpha: 1)
        material.shininess = 0.3
        node.addChildNode(skin)
        paint { _ in nil }
        if let standing = Self.standing { apply(standing) }
    }

    func apply(_ pose: Pose) {
        bones.first?.simdPosition = pose.root
        for (bone, turn) in zip(bones, pose.turns) { bone.simdOrientation = turn }
    }

    /// Colors each muscle; nil leaves it the color of the body.
    func paint(body: UIColor = UIColor(white: 0.52, alpha: 1), shorts: UIColor = UIColor(white: 0.13, alpha: 1),
               _ color: (String) -> UIColor?) {
        let base = Self.linear(body), cloth = Self.linear(shorts)
        let tints = mesh.info.muscles.map { color($0).map(Self.linear) }
        var colors = [SIMD3<Float>](repeating: base, count: mesh.points.count)
        for i in colors.indices {
            var value = simd_mix(base, cloth, SIMD3(repeating: Float(mesh.shorts[i]) / 255))
            for k in i * 3 ..< i * 3 + 3 where mesh.muscles[k] != 255 {
                guard let tint = tints[Int(mesh.muscles[k])] else { continue }
                value += (tint - value) * (Float(mesh.shares[k]) / 255)
            }
            colors[i] = value
        }
        let data = colors.withUnsafeBytes { Data($0) }
        let source = SCNGeometrySource(data: data, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                       componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0,
                                       dataStride: MemoryLayout<SIMD3<Float>>.stride)
        let geometry = SCNGeometry(sources: mesh.sources + [source], elements: [mesh.element])
        geometry.materials = [material]
        let inverses = mesh.info.bones.map { bone in
            NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-bone.rest[0], -bone.rest[1], -bone.rest[2]))
        }
        let skinner = SCNSkinner(baseGeometry: geometry, bones: bones, boneInverseBindTransforms: inverses,
                                 boneWeights: mesh.boneWeights, boneIndices: mesh.boneIndices)
        skinner.skeleton = bones.first
        skin.geometry = geometry
        skin.skinner = skinner
    }

    /// The muscle at a triangle, for `SCNHitTestResult.faceIndex`; nil for the head, hands and joints.
    func muscle(atFace face: Int) -> String? {
        guard face >= 0, face * 3 + 2 < mesh.triangles.count else { return nil }
        var shares: [UInt8: Int] = [:]
        for corner in mesh.triangles[face * 3 ..< face * 3 + 3] {
            for k in Int(corner) * 3 ..< Int(corner) * 3 + 3 where mesh.muscles[k] != 255 {
                shares[mesh.muscles[k], default: 0] += Int(mesh.shares[k])
            }
        }
        // More body than muscle doesn't count.
        guard let top = shares.max(by: { $0.value < $1.value }), top.value > 255 else { return nil }
        return mesh.info.muscles[Int(top.key)]
    }

    // MARK: Loading

    /// Point colors aren't converted from sRGB for us, unlike material colors.
    private static func linear(_ color: UIColor) -> SIMD3<Float> {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: nil)
        func convert(_ v: CGFloat) -> Float { Float(v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)) }
        return SIMD3(convert(r), convert(g), convert(b))
    }

    private static func load() -> Mesh? {
        guard let infoURL = Bundle.main.url(forResource: "Figure", withExtension: "json"),
              let binURL = Bundle.main.url(forResource: "Figure", withExtension: "bin"),
              let infoData = try? Data(contentsOf: infoURL), let info = try? JSONDecoder().decode(Info.self, from: infoData),
              let data = try? Data(contentsOf: binURL), data.count > 12, data.prefix(4) == Data("HAF1".utf8) else { return nil }
        var reader = ByteReader(data: data, offset: 4)
        let count = Int(reader.next(UInt32.self)), faces = Int(reader.next(UInt32.self))
        guard data.count == 12 + count * 27 + faces * 6 else { return nil }
        let xyz = reader.array(Float.self, count * 3)
        let triangles = reader.array(UInt16.self, faces * 3)
        let indices = reader.array(UInt8.self, count * 4)
        let weights = reader.array(UInt8.self, count * 4)
        let muscles = reader.array(UInt8.self, count * 3)
        let shares = reader.array(UInt8.self, count * 3)
        let shorts = reader.array(UInt8.self, count)

        let points = (0..<count).map { SIMD3(xyz[$0 * 3], xyz[$0 * 3 + 1], xyz[$0 * 3 + 2]) }
        var normals = [SIMD3<Float>](repeating: .zero, count: count)
        for face in 0..<faces {
            let a = Int(triangles[face * 3]), b = Int(triangles[face * 3 + 1]), c = Int(triangles[face * 3 + 2])
            let normal = simd_cross(points[b] - points[a], points[c] - points[a])
            normals[a] += normal; normals[b] += normal; normals[c] += normal
        }
        let sources = [SCNGeometrySource(vertices: points.map { SCNVector3($0) }),
                       SCNGeometrySource(normals: normals.map { SCNVector3(simd_length($0) > 0 ? simd_normalize($0) : $0) })]
        let boneIndices = SCNGeometrySource(data: Data(indices), semantic: .boneIndices, vectorCount: count, usesFloatComponents: false,
                                            componentsPerVector: 4, bytesPerComponent: 1, dataOffset: 0, dataStride: 4)
        let floats = weights.map { Float($0) / 255 }
        let boneWeights = SCNGeometrySource(data: floats.withUnsafeBytes { Data($0) }, semantic: .boneWeights, vectorCount: count,
                                            usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        return Mesh(info: info, points: points, triangles: triangles, sources: sources,
                    element: SCNGeometryElement(indices: triangles, primitiveType: .triangles),
                    boneIndices: boneIndices, boneWeights: boneWeights, muscles: muscles, shares: shares, shorts: shorts)
    }
}

/// Reads numbers one after the other. Everything is little-endian, like the phone.
struct ByteReader {
    let data: Data
    var offset: Int

    mutating func next<T>(_ type: T.Type) -> T {
        defer { offset += MemoryLayout<T>.size }
        return data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: type) }
    }

    mutating func array<T>(_ type: T.Type, _ count: Int) -> [T] {
        (0..<count).map { _ in next(type) }
    }
}
