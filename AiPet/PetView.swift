import AppKit

class PetView: NSView {
    var pet: PetState!
    weak var controller: PetController?

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let side = min(bounds.width, bounds.height)
        let origin = CGPoint(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2)

        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: side / 64.0, y: side / 64.0)

        if pet.direction == -1 {
            ctx.translateBy(x: 64, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }

        drawShadow(ctx)

        switch pet.state {
        case .walking:
            drawStandingPet(ctx, pose: .walking((pet.animFrame / 8) % 4), blink: false)
        case .idle:
            drawStandingPet(ctx, pose: .idle, blink: (pet.animFrame / 20) % 2 == 1)
        case .sitting:
            drawSittingPet(ctx, blink: false)
        case .sleeping:
            drawSleepingPet(ctx, breath: (pet.animFrame / 30) % 2)
        }

        ctx.restoreGState()
    }

    override func mouseDown(with event: NSEvent) {
        controller?.handleClick()
    }

    // MARK: - Cartoon Renderer

    private enum Pose {
        case idle
        case walking(Int)
    }

    private var colors: PetColors {
        switch pet.petType {
        case "dog":
            return PetColors(
                body: NSColor(red: 0.78, green: 0.55, blue: 0.34, alpha: 1),
                bodyDark: NSColor(red: 0.47, green: 0.30, blue: 0.18, alpha: 1),
                bodyLight: NSColor(red: 0.98, green: 0.82, blue: 0.61, alpha: 1),
                eyes: NSColor(red: 0.10, green: 0.09, blue: 0.08, alpha: 1),
                eyeShine: .white,
                nose: NSColor(red: 0.11, green: 0.10, blue: 0.10, alpha: 1),
                accent: NSColor(red: 0.95, green: 0.42, blue: 0.46, alpha: 1),
                paws: NSColor(red: 0.98, green: 0.82, blue: 0.61, alpha: 1)
            )
        case "bunny":
            return PetColors(
                body: NSColor(red: 0.95, green: 0.92, blue: 0.88, alpha: 1),
                bodyDark: NSColor(red: 0.68, green: 0.63, blue: 0.60, alpha: 1),
                bodyLight: .white,
                eyes: NSColor(red: 0.50, green: 0.12, blue: 0.18, alpha: 1),
                eyeShine: .white,
                nose: NSColor(red: 1.00, green: 0.48, blue: 0.62, alpha: 1),
                accent: NSColor(red: 1.00, green: 0.72, blue: 0.80, alpha: 1),
                paws: .white
            )
        default:
            return PetColors(
                body: NSColor(red: 1.00, green: 0.66, blue: 0.24, alpha: 1),
                bodyDark: NSColor(red: 0.76, green: 0.40, blue: 0.13, alpha: 1),
                bodyLight: NSColor(red: 1.00, green: 0.84, blue: 0.58, alpha: 1),
                eyes: NSColor(red: 0.10, green: 0.09, blue: 0.08, alpha: 1),
                eyeShine: .white,
                nose: NSColor(red: 1.00, green: 0.45, blue: 0.52, alpha: 1),
                accent: NSColor(red: 1.00, green: 0.52, blue: 0.56, alpha: 1),
                paws: NSColor(red: 1.00, green: 0.84, blue: 0.58, alpha: 1)
            )
        }
    }

    private func drawStandingPet(_ ctx: CGContext, pose: Pose, blink: Bool) {
        let c = colors
        let bob: CGFloat
        let leftLeg: CGFloat
        let rightLeg: CGFloat
        let tailLift: CGFloat

        switch pose {
        case .idle:
            bob = 0
            leftLeg = 0
            rightLeg = 0
            tailLift = 0
        case .walking(let frame):
            bob = frame == 1 || frame == 3 ? 1.2 : 0
            leftLeg = frame == 0 ? 2.0 : frame == 2 ? -1.5 : 0
            rightLeg = frame == 2 ? 2.0 : frame == 0 ? -1.5 : 0
            tailLift = frame % 2 == 0 ? 2.0 : -1.0
        }

        ctx.saveGState()
        ctx.translateBy(x: 0, y: bob)

        drawTail(ctx, base: CGPoint(x: 46, y: 31), lift: tailLift)
        drawBody(ctx, rect: CGRect(x: 20, y: 17, width: 30, height: 27), squash: 0)
        drawBelly(ctx, rect: CGRect(x: 27, y: 20, width: 15, height: 16))

        drawLeg(ctx, hip: CGPoint(x: 28, y: 20), footX: 26 + leftLeg, c: c)
        drawLeg(ctx, hip: CGPoint(x: 42, y: 20), footX: 42 + rightLeg, c: c)

        drawHead(ctx, center: CGPoint(x: 30, y: 42), blink: blink, sleepy: false, sitting: false)
        ctx.restoreGState()
    }

    private func drawSittingPet(_ ctx: CGContext, blink: Bool) {
        drawTail(ctx, base: CGPoint(x: 23, y: 24), lift: -4)
        drawBody(ctx, rect: CGRect(x: 18, y: 14, width: 31, height: 32), squash: 1.5)
        drawBelly(ctx, rect: CGRect(x: 27, y: 18, width: 15, height: 18))
        drawPaw(ctx, CGRect(x: 21, y: 11, width: 11, height: 7))
        drawPaw(ctx, CGRect(x: 37, y: 11, width: 11, height: 7))
        drawHead(ctx, center: CGPoint(x: 31, y: 42), blink: blink, sleepy: false, sitting: true)
    }

    private func drawSleepingPet(_ ctx: CGContext, breath: Int) {
        let c = colors
        let rise = breath == 0 ? CGFloat(0) : CGFloat(1.4)

        ctx.saveGState()
        ctx.translateBy(x: 0, y: rise)
        drawBody(ctx, rect: CGRect(x: 17, y: 14, width: 34, height: 28), squash: 2)
        drawBelly(ctx, rect: CGRect(x: 26, y: 17, width: 17, height: 14))
        drawCurlTail(ctx)
        drawEar(ctx, points: [CGPoint(x: 24, y: 40), CGPoint(x: 19, y: 48), CGPoint(x: 31, y: 43)], inner: CGPoint(x: 23, y: 42))
        drawEar(ctx, points: [CGPoint(x: 38, y: 40), CGPoint(x: 47, y: 45), CGPoint(x: 41, y: 34)], inner: CGPoint(x: 39, y: 39))
        drawHeadBase(ctx, center: CGPoint(x: 31, y: 37), radius: 13)
        drawClosedEye(ctx, from: CGPoint(x: 25, y: 39), to: CGPoint(x: 30, y: 39))
        drawClosedEye(ctx, from: CGPoint(x: 34, y: 39), to: CGPoint(x: 39, y: 39))
        fillEllipse(ctx, CGRect(x: 30, y: 34, width: 4, height: 3), c.nose)
        ctx.restoreGState()

        drawSleepMarks(ctx, offset: breath == 0 ? 0 : 2)
    }

    private func drawHead(_ ctx: CGContext, center: CGPoint, blink: Bool, sleepy: Bool, sitting: Bool) {
        switch pet.petType {
        case "dog":
            drawDogEars(ctx, center: center, sitting: sitting)
        case "bunny":
            drawBunnyEars(ctx, center: center, sitting: sitting)
        default:
            drawCatEars(ctx, center: center, sitting: sitting)
        }

        drawHeadBase(ctx, center: center, radius: 13.5)

        if pet.petType == "dog" {
            drawSnout(ctx, center: CGPoint(x: center.x, y: center.y - 5))
        }

        if blink || sleepy {
            drawClosedEye(ctx, from: CGPoint(x: center.x - 8, y: center.y + 1), to: CGPoint(x: center.x - 3, y: center.y + 1))
            drawClosedEye(ctx, from: CGPoint(x: center.x + 3, y: center.y + 1), to: CGPoint(x: center.x + 8, y: center.y + 1))
        } else {
            drawEye(ctx, center: CGPoint(x: center.x - 6, y: center.y + 2))
            drawEye(ctx, center: CGPoint(x: center.x + 6, y: center.y + 2))
        }

        fillEllipse(ctx, CGRect(x: center.x - 2.2, y: center.y - 4.8, width: 4.4, height: 3.6), colors.nose)
        drawMouth(ctx, center: CGPoint(x: center.x, y: center.y - 5.5))
    }

    private func drawCatEars(_ ctx: CGContext, center: CGPoint, sitting: Bool) {
        drawEar(ctx, points: [
            CGPoint(x: center.x - 13, y: center.y + 8),
            CGPoint(x: center.x - 10, y: center.y + 22),
            CGPoint(x: center.x - 2, y: center.y + 10)
        ], inner: CGPoint(x: center.x - 9, y: center.y + 11))
        drawEar(ctx, points: [
            CGPoint(x: center.x + 2, y: center.y + 10),
            CGPoint(x: center.x + 11, y: center.y + 22),
            CGPoint(x: center.x + 13, y: center.y + 8)
        ], inner: CGPoint(x: center.x + 8, y: center.y + 11))
    }

    private func drawDogEars(_ ctx: CGContext, center: CGPoint, sitting: Bool) {
        let c = colors
        let left = roundedPath(rect: CGRect(x: center.x - 18, y: center.y - 1, width: 9, height: 20), radius: 4)
        let right = roundedPath(rect: CGRect(x: center.x + 9, y: center.y - 1, width: 9, height: 20), radius: 4)
        fillPath(ctx, left, c.bodyDark)
        fillPath(ctx, right, c.bodyDark)
    }

    private func drawBunnyEars(_ ctx: CGContext, center: CGPoint, sitting: Bool) {
        let c = colors
        let lean: CGFloat = sitting ? 0 : 1
        let left = roundedPath(rect: CGRect(x: center.x - 10 - lean, y: center.y + 10, width: 7, height: 25), radius: 3.5)
        let right = roundedPath(rect: CGRect(x: center.x + 3 + lean, y: center.y + 10, width: 7, height: 25), radius: 3.5)
        fillPath(ctx, left, c.body)
        strokePath(ctx, left, c.bodyDark, width: 1.4)
        fillPath(ctx, right, c.body)
        strokePath(ctx, right, c.bodyDark, width: 1.4)
        fillEllipse(ctx, CGRect(x: center.x - 8.2 - lean, y: center.y + 14, width: 3.8, height: 17), c.accent)
        fillEllipse(ctx, CGRect(x: center.x + 4.8 + lean, y: center.y + 14, width: 3.8, height: 17), c.accent)
    }

    private func drawEar(_ ctx: CGContext, points: [CGPoint], inner: CGPoint) {
        let c = colors
        let ear = CGMutablePath()
        ear.move(to: points[0])
        ear.addLine(to: points[1])
        ear.addLine(to: points[2])
        ear.closeSubpath()
        fillPath(ctx, ear, c.body)
        strokePath(ctx, ear, c.bodyDark, width: 1.4)
        fillEllipse(ctx, CGRect(x: inner.x - 2, y: inner.y - 1, width: 5, height: 7), c.accent)
    }

    private func drawHeadBase(_ ctx: CGContext, center: CGPoint, radius: CGFloat) {
        let c = colors
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        fillEllipse(ctx, rect, c.body)
        strokeEllipse(ctx, rect, c.bodyDark, width: 1.8)
        fillEllipse(ctx, CGRect(x: center.x - 7, y: center.y - 9, width: 14, height: 8), c.bodyLight.withAlphaComponent(0.72))
    }

    private func drawBody(_ ctx: CGContext, rect: CGRect, squash: CGFloat) {
        let adjusted = rect.insetBy(dx: 0, dy: squash)
        fillEllipse(ctx, adjusted, colors.body)
        strokeEllipse(ctx, adjusted, colors.bodyDark, width: 1.8)
    }

    private func drawBelly(_ ctx: CGContext, rect: CGRect) {
        fillEllipse(ctx, rect, colors.bodyLight.withAlphaComponent(0.78))
    }

    private func drawTail(_ ctx: CGContext, base: CGPoint, lift: CGFloat) {
        let path = CGMutablePath()
        path.move(to: base)

        switch pet.petType {
        case "dog":
            path.addCurve(to: CGPoint(x: 57, y: 37 + lift), control1: CGPoint(x: 51, y: 34), control2: CGPoint(x: 53, y: 40 + lift))
        case "bunny":
            fillEllipse(ctx, CGRect(x: 47, y: 27 + lift * 0.4, width: 10, height: 10), colors.bodyLight)
            strokeEllipse(ctx, CGRect(x: 47, y: 27 + lift * 0.4, width: 10, height: 10), colors.bodyDark, width: 1.2)
            return
        default:
            path.addCurve(to: CGPoint(x: 57, y: 43 + lift), control1: CGPoint(x: 50, y: 32), control2: CGPoint(x: 50, y: 46 + lift))
        }

        strokePath(ctx, path, colors.bodyDark, width: 6.5, lineCap: .round)
        strokePath(ctx, path, colors.body, width: 4.0, lineCap: .round)
    }

    private func drawCurlTail(_ ctx: CGContext) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 22, y: 22))
        path.addCurve(to: CGPoint(x: 45, y: 24), control1: CGPoint(x: 17, y: 10), control2: CGPoint(x: 44, y: 9))
        strokePath(ctx, path, colors.bodyDark, width: 7, lineCap: .round)
        strokePath(ctx, path, colors.body, width: 4.4, lineCap: .round)
    }

    private func drawLeg(_ ctx: CGContext, hip: CGPoint, footX: CGFloat, c: PetColors) {
        let path = CGMutablePath()
        path.move(to: hip)
        path.addLine(to: CGPoint(x: footX, y: 13))
        strokePath(ctx, path, c.bodyDark, width: 4.2, lineCap: .round)
        strokePath(ctx, path, c.body, width: 3.0, lineCap: .round)
        drawPaw(ctx, CGRect(x: footX - 4.2, y: 9, width: 9, height: 5.4))
    }

    private func drawPaw(_ ctx: CGContext, _ rect: CGRect) {
        fillEllipse(ctx, rect, colors.paws)
        strokeEllipse(ctx, rect, colors.bodyDark.withAlphaComponent(0.78), width: 1)
    }

    private func drawEye(_ ctx: CGContext, center: CGPoint) {
        fillEllipse(ctx, CGRect(x: center.x - 2.6, y: center.y - 3, width: 5.2, height: 6), colors.eyes)
        fillEllipse(ctx, CGRect(x: center.x - 0.8, y: center.y + 0.7, width: 1.8, height: 1.8), colors.eyeShine)
    }

    private func drawClosedEye(_ ctx: CGContext, from: CGPoint, to: CGPoint) {
        let path = CGMutablePath()
        path.move(to: from)
        path.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: from.y - 2))
        strokePath(ctx, path, colors.bodyDark, width: 1.7, lineCap: .round)
    }

    private func drawMouth(_ ctx: CGContext, center: CGPoint) {
        let left = CGMutablePath()
        left.move(to: center)
        left.addQuadCurve(to: CGPoint(x: center.x - 4, y: center.y - 1.8), control: CGPoint(x: center.x - 2, y: center.y - 4))
        let right = CGMutablePath()
        right.move(to: center)
        right.addQuadCurve(to: CGPoint(x: center.x + 4, y: center.y - 1.8), control: CGPoint(x: center.x + 2, y: center.y - 4))
        strokePath(ctx, left, colors.bodyDark.withAlphaComponent(0.75), width: 1.1, lineCap: .round)
        strokePath(ctx, right, colors.bodyDark.withAlphaComponent(0.75), width: 1.1, lineCap: .round)
    }

    private func drawSnout(_ ctx: CGContext, center: CGPoint) {
        fillEllipse(ctx, CGRect(x: center.x - 7, y: center.y - 4, width: 14, height: 9), colors.bodyLight)
    }

    private func drawShadow(_ ctx: CGContext) {
        fillEllipse(ctx, CGRect(x: 13, y: 5, width: 39, height: 8), NSColor(white: 0, alpha: 0.16))
    }

    private func drawSleepMarks(_ ctx: CGContext, offset: CGFloat) {
        let small = CGMutablePath()
        small.move(to: CGPoint(x: 49, y: 46 + offset))
        small.addLine(to: CGPoint(x: 56, y: 46 + offset))
        small.addLine(to: CGPoint(x: 49, y: 52 + offset))
        small.addLine(to: CGPoint(x: 56, y: 52 + offset))
        strokePath(ctx, small, NSColor(white: 0.42, alpha: 0.75), width: 1.8, lineCap: .round)

        let big = CGMutablePath()
        big.move(to: CGPoint(x: 54, y: 55 + offset))
        big.addLine(to: CGPoint(x: 63, y: 55 + offset))
        big.addLine(to: CGPoint(x: 54, y: 63 + offset))
        big.addLine(to: CGPoint(x: 63, y: 63 + offset))
        strokePath(ctx, big, NSColor(white: 0.42, alpha: 0.58), width: 2, lineCap: .round)
    }

    // MARK: - Drawing Helpers

    private func fillEllipse(_ ctx: CGContext, _ rect: CGRect, _ color: NSColor) {
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: rect)
    }

    private func strokeEllipse(_ ctx: CGContext, _ rect: CGRect, _ color: NSColor, width: CGFloat) {
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: rect)
    }

    private func fillPath(_ ctx: CGContext, _ path: CGPath, _ color: NSColor) {
        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    private func strokePath(_ ctx: CGContext, _ path: CGPath, _ color: NSColor, width: CGFloat, lineCap: CGLineCap = .butt) {
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(lineCap)
        ctx.strokePath()
    }

    private func roundedPath(rect: CGRect, radius: CGFloat) -> CGPath {
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
}

// MARK: - Color Palette

struct PetColors {
    let body: NSColor
    let bodyDark: NSColor
    let bodyLight: NSColor
    let eyes: NSColor
    let eyeShine: NSColor
    let nose: NSColor
    let accent: NSColor
    let paws: NSColor
}
