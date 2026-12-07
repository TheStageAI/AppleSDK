// Sample notes. Queries in the README use none of their words.
struct Note: Codable {
    let id: Int
    let title: String
    let body: String
}

let sample_notes: [Note] = [
    Note(id: 1, title: "Lake house",
         body: "Router key is on the fridge, network BlueFern."),
    Note(id: 2, title: "Anna",
         body: "Pay Anna back 40 € for the concert tickets."),
    Note(id: 3, title: "Car",
         body: "Winter tyres at the garage on Elm Street, pick up by May."),
    Note(id: 4, title: "Dentist",
         body: "Cleaning on the 14th at 9:30, bring the insurance card."),
    Note(id: 5, title: "Gift ideas",
         body: "Mum likes orchids and crime novels."),
    Note(id: 6, title: "Recipe",
         body: "Lentil soup: onion, carrot, red lentils, cumin, 25 minutes."),
    Note(id: 7, title: "Flight",
         body: "Booking ref KX7Q2P, seat 14C, bag drop closes 45 min before."),
    Note(id: 8, title: "Plants",
         body: "Water the ficus every Sunday, the cactus once a month."),
    Note(id: 9, title: "Gym",
         body: "Membership renews on the 1st, cancel two weeks before."),
    Note(id: 10, title: "Kids",
         body: "School trip form due Friday, 12 € in cash."),
    Note(id: 11, title: "Laptop",
         body: "Warranty until March 2027, serial in the box under the bed."),
    Note(id: 12, title: "Neighbour",
         body: "Spare key with Mrs. Kowalski in flat 3."),
]
