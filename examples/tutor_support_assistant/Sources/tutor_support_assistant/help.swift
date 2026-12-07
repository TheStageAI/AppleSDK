// The help center that ships with the app: eight short articles.
// search_help embeds them once and answers from the closest ones.

struct Article: Sendable {
    let id: String
    let title: String
    let body: String
}

let articles: [Article] = [
    Article(
        id: "late",
        title: "My order is late",
        body: "Check the live status in Orders. If the courier is more "
            + "than 20 minutes past the estimate, we refund the delivery "
            + "fee automatically. You don't need to ask."
    ),
    Article(
        id: "missing",
        title: "An item was missing",
        body: "Request a refund for the missing item within 48 hours of "
            + "delivery. Pick the item in the order and confirm. A "
            + "support agent reviews it within 24 hours."
    ),
    Article(
        id: "wrong",
        title: "I got the wrong item",
        body: "Request a refund for the wrong item within 48 hours of "
            + "delivery, and add a photo if you can. A support agent "
            + "reviews it within 24 hours."
    ),
    Article(
        id: "refund-time",
        title: "When will I get my refund?",
        body: "Approved refunds go back to the original payment method in "
            + "3 to 5 business days. Refunds to app credit are instant."
    ),
    Article(
        id: "cancel",
        title: "Cancel an order",
        body: "You can cancel for free until the restaurant accepts the "
            + "order. After that, cancelling is only possible if the "
            + "restaurant agrees."
    ),
    Article(
        id: "address",
        title: "Change the delivery address",
        body: "You can change the address until the courier picks up the "
            + "order. Open the order and tap Address. After pickup, call "
            + "the courier from the order screen."
    ),
    Article(
        id: "allergens",
        title: "Allergens and ingredients",
        body: "Each restaurant lists allergens on its menu. For severe "
            + "allergies, call the restaurant before ordering: kitchens "
            + "may handle allergens."
    ),
    Article(
        id: "charged-twice",
        title: "I was charged twice",
        body: "A second charge is usually a temporary hold that "
            + "disappears within 3 business days. If it is still there "
            + "after that, contact a human agent."
    ),
]
