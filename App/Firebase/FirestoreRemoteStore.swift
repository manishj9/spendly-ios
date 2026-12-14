import Foundation
import FirebaseFirestore
import SpendlyCore

/// Firestore implementation of `RemoteStore`. Data lives under users/{uid}/expenses/{expenseID},
/// and the security rules in firebase/firestore.rules stop one user reading another's data.
struct FirestoreRemoteStore: RemoteStore {
    let userID: String

    private var collection: CollectionReference {
        Firestore.firestore().collection("users").document(userID).collection("expenses")
    }

    /// Writes `updatedAt` as `FieldValue.serverTimestamp()` rather than trusting the device's
    /// own clock, then reads each document back to learn what Firestore actually stamped it
    /// with — that's the value `SyncEngine` keeps locally, so conflicts are resolved on
    /// Firestore's clock, immune to any one device's clock being wrong. No compare-and-set is
    /// needed: whichever write Firestore processes last simply gets the latest server time.
    func push(_ records: [ExpenseDTO]) async throws -> [UUID: Date] {
        var confirmed: [UUID: Date] = [:]
        for record in records {
            let ref = collection.document(record.id.uuidString)
            try await ref.setData(Self.encode(record))
            let written = try await ref.getDocument()
            if let serverTime = (written.data()?["updatedAt"] as? Timestamp)?.dateValue() {
                confirmed[record.id] = serverTime
            }
        }
        return confirmed
    }

    func fetch(since: Date?) async throws -> [ExpenseDTO] {
        var query: Query = collection.order(by: "updatedAt")
        if let since { query = query.whereField("updatedAt", isGreaterThanOrEqualTo: Timestamp(date: since)) }
        let snapshot = try await query.getDocuments()
        return snapshot.documents.compactMap(Self.decode)
    }

    /// Hard-deletes every document in this user's expenses collection. Only called when the
    /// owner deletes their account; everyday deletes stay soft so they can sync to other devices.
    func deleteAllRemoteExpenses() async throws {
        let documents = try await collection.getDocuments().documents
        var start = 0
        while start < documents.count {
            let end = min(start + 500, documents.count) // Firestore caps a batch at 500 writes.
            let batch = Firestore.firestore().batch()
            for document in documents[start..<end] { batch.deleteDocument(document.reference) }
            try await batch.commit()
            start = end
        }
    }

    private static func encode(_ r: ExpenseDTO) -> [String: Any] {
        ["amountMinor": r.amountMinor,
         "category": r.category,
         "note": r.note,
         "date": Timestamp(date: r.date),
         "createdAt": Timestamp(date: r.createdAt),
         "updatedAt": FieldValue.serverTimestamp(),
         "isDeleted": r.isDeleted,
         "currencyCode": r.currencyCode]
    }

    private static func decode(_ doc: QueryDocumentSnapshot) -> ExpenseDTO? {
        let data = doc.data()
        guard let id = UUID(uuidString: doc.documentID),
              let amount = data["amountMinor"] as? Int,
              let category = data["category"] as? String,
              let date = (data["date"] as? Timestamp)?.dateValue(),
              let createdAt = (data["createdAt"] as? Timestamp)?.dateValue(),
              let updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()
        else { return nil }
        return ExpenseDTO(id: id, amountMinor: amount, category: category,
                          note: data["note"] as? String ?? "",
                          date: date, createdAt: createdAt, updatedAt: updatedAt,
                          isDeleted: data["isDeleted"] as? Bool ?? false,
                          // Missing on documents written before currency support shipped.
                          currencyCode: data["currencyCode"] as? String ?? Money.homeCurrency)
    }
}
