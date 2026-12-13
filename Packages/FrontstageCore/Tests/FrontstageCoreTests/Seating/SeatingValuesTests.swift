import Foundation
import Testing

@testable import FrontstageCore

@Suite("Seating Values") struct SeatingValuesTests {
  @Test func normalizedName() {
    #expect(Student.normalizedName("  Max M. ") == "Max M.")
    #expect(Student.normalizedName("") == nil)
    #expect(Student.normalizedName("   ") == nil)
    #expect(Student.normalizedName(String(repeating: "a", count: 40)) != nil)
    #expect(Student.normalizedName(String(repeating: "a", count: 41)) == nil)
  }

  @Test func apartIsSymmetric() {
    #expect(SeatingRule.apart(A, B) == SeatingRule.apart(B, A))
    #expect(SeatingRule.apart(A, B).hashValue == SeatingRule.apart(B, A).hashValue)
    #expect(Set([SeatingRule.apart(A, B), .apart(B, A)]).count == 1)
    #expect(SeatingRule.apart(A, B) != SeatingRule.apart(A, C))
  }

  @Test func rulesKnowWishesAndStudents() {
    #expect(!SeatingRule.front(student: A).isWish)
    #expect(SeatingRule.preferFront(student: A).isWish)
    #expect(SeatingRule.alternateGender.isWish)
    #expect(SeatingRule.alternateGender.students.isEmpty)
    #expect(SeatingRule.apart(A, B).students == [A, B])
    #expect(SeatingRule.fixedSeat(student: C, seat: seat(0, 1)).students == [C])
  }

  @Test func arrangementTextRoundTrips() {
    var arrangement = SeatingArrangement()
    arrangement.seats[seat(0, 1)] = B
    arrangement.seats[seat(0, 0)] = A
    let text = arrangement.text
    #expect(text == "0,0=\(A.uuidString);0,1=\(B.uuidString)")
    #expect(SeatingArrangement(text: text) == arrangement)
    #expect(SeatingArrangement(text: "").seats.isEmpty)

    let broken = SeatingArrangement(text: "0,0=kaputt;1,1=\(C.uuidString);x;2=\(D.uuidString)")
    #expect(broken.seats == [seat(1, 1): C])

    let doubled = SeatingArrangement(text: "0,0=\(A.uuidString);0,1=\(A.uuidString)")
    #expect(doubled.seats == [seat(0, 0): A])

    let restricted = SeatingArrangement(text: "0,0=\(A.uuidString);0,1=\(B.uuidString);1,0=\(C.uuidString)")
      .restricted(to: layout("x./x."), students: [A, B])
    #expect(restricted.seats == [seat(0, 0): A])
    #expect(restricted.seat(of: A) == seat(0, 0))
    #expect(restricted.seat(of: B) == nil)
  }

  @Test func arrangementSwap() {
    var arrangement = SeatingArrangement(seats: [seat(0, 0): A, seat(0, 1): B])
    arrangement.swap(seat(0, 0), seat(0, 1))
    #expect(arrangement.seats == [seat(0, 0): B, seat(0, 1): A])
    arrangement.swap(seat(0, 0), seat(1, 1))
    #expect(arrangement.seats == [seat(1, 1): B, seat(0, 1): A])
  }

  @Test func splitMixKnownValues() {
    var zero = SplitMix64(seed: 0)
    #expect(zero.next() == 0xE220_A839_7B1D_CDAF)
    #expect(zero.next() == 0x6E78_9E6A_A1B9_65F4)
    #expect(zero.next() == 0x06C4_5D18_8009_454F)
    var answer = SplitMix64(seed: 42)
    #expect(answer.next() == 0xBDD7_3226_2FEB_6E95)
  }

  @Test func splitMixShuffleIsRepeatable() {
    var first = SplitMix64(seed: 7)
    var second = SplitMix64(seed: 7)
    var a = Array(0..<20)
    var b = Array(0..<20)
    first.shuffle(&a)
    second.shuffle(&b)
    #expect(a == b)
    #expect(a.sorted() == Array(0..<20))
    #expect(a != Array(0..<20))
  }
}
