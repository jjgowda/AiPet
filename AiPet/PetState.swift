import Foundation

enum PetAnimState {
    case walking
    case idle
    case sitting
    case sleeping
}

class PetState {
    var petType: String = "cat"
    var x: CGFloat = 400
    var direction: Int = 1    // 1 = right, -1 = left
    var baseSpeed: CGFloat = 1.2
    var speedMultiplier: CGFloat = 1.0
    var size: CGFloat = 64
    var state: PetAnimState = .walking
    var animFrame: Int = 0
    var idleEndTime: CFTimeInterval = 0
    var dockX: CGFloat = 0
    var dockWidth: CGFloat = 800
}
