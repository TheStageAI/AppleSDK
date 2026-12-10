// Search by meaning in a notes app: every note is embedded once and
// stored with its vector; a query finds the closest notes even when no
// word matches. The code of the tutorial "Search by meaning in a notes
// app".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IOLBF, 0)

// ---------------------------------------------------------------------
// Setup: token
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let min_score = Float(env["FLOOR"] ?? "") ?? 0.3
let index_path = "index.json"

try await TheStageAI.shared.initialize(api_token: token)

// ---------------------------------------------------------------------
// Step 1: load the embedding model
// ---------------------------------------------------------------------

let embedder = try await EmbeddingPipeline(
    engines_path: "TheStageAI/embeddinggemma-2",
    modalities: [.TEXT]
)

// ---------------------------------------------------------------------
// Step 2: embed and store every note (here the "database" is a JSON
// file; in an app, a BLOB column in SQLite, Core Data or SwiftData)
// ---------------------------------------------------------------------

struct Stored: Codable {
    let note: Note
    let vector: [Float]
    let space_id: String
}

@MainActor
func index(_ note: Note) async throws -> Stored {
    let r = try await embedder.infer(
        text: note.title + "\n" + note.body,
        task: .DOCUMENT
    )
    return Stored(note: note, vector: r.embedding, space_id: r.embedding_space_id)
}

var db: [Stored] = (try? JSONDecoder().decode(
    [Stored].self,
    from: Data(contentsOf: URL(fileURLWithPath: index_path))
)) ?? []

// ---------------------------------------------------------------------
// Step 4: keep the index correct (new notes, or another model / size)
// ---------------------------------------------------------------------

let current = try await embedder.infer(
    text: "x",
    task: .DOCUMENT
).embedding_space_id
let fresh = Set(db.filter { $0.space_id == current }.map { $0.note.id })
let t_index = Date()
var indexed = 0
for note in sample_notes where !fresh.contains(note.id) {
    db.removeAll { $0.note.id == note.id }
    db.append(try await index(note))
    indexed += 1
}
try JSONEncoder().encode(db).write(to: URL(fileURLWithPath: index_path))
print("index: \(db.count) notes, \(indexed) embedded now"
    + " (\(String(format: "%.2f", Date().timeIntervalSince(t_index))) s),"
    + " space \(current)")

// ---------------------------------------------------------------------
// Step 3: search
// ---------------------------------------------------------------------

// Vectors are normalized, so the dot product is the cosine similarity.
// A plain loop with explicit types also keeps the compiler fast.
func dot(_ a: [Float], _ b: [Float]) -> Float {
    var sum: Float = 0
    for i in 0..<min(a.count, b.count) {
        sum += a[i] * b[i]
    }
    return sum
}

@MainActor
func search(_ text: String) async throws -> [(Note, Float)] {
    let q = try await embedder.infer(text: text, task: .QUERY).embedding
    return db
        .map { s in (s.note, dot(q, s.vector)) }
        .filter { $0.1 > min_score }
        .sorted { $0.1 > $1.1 }
        .prefix(3)
        .map { $0 }
}

let queries = CommandLine.arguments.count > 1
    ? Array(CommandLine.arguments.dropFirst())
    : ["wifi password for the cabin", "money owed", "when is my flight"]
for query in queries {
    print("\n> \(query)")
    let hits = try await search(query)
    if hits.isEmpty {
        print("  (nothing above \(min_score))")
    }
    for (note, score) in hits {
        print("  \(String(format: "%.2f", score))  \(note.title): \(note.body)")
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
