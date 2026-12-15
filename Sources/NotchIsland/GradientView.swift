import SwiftUI

/// Bande noire horizontale de la hauteur de la barre de menus, centrée sur l'encoche.
/// De chaque côté : une zone pleine, puis un fondu vers le transparent.
///  - Jusqu'où (`gradientReach`) : longueur totale de chaque côté, en part de l'espace jusqu'au bord de l'écran.
///  - Zone pleine (`gradientSolid`) : part de cette longueur qui reste noire avant le fondu.
///  - Échelle du fondu (`gradientCurve`) : forme de la transition (longue, linéaire ou courte).
///  - Opacité (`gradientIntensity`) : noir maximal.
struct GradientView: View {
    @ObservedObject var settings: AppSettings
    let notchWidth: CGFloat

    /// Largeur totale de la bande pour un écran donné.
    static func barWidth(screenWidth: CGFloat, notchWidth: CGFloat, reach: Double) -> CGFloat {
        let side = max(screenWidth - notchWidth, 0) / 2 * CGFloat(min(max(reach, 0), 1))
        return notchWidth + 2 * side
    }

    var body: some View {
        GeometryReader { geo in
            LinearGradient(stops: stops(totalWidth: geo.size.width),
                           startPoint: .leading,
                           endPoint: .trailing)
        }
        .ignoresSafeArea()
    }

    private func stops(totalWidth: CGFloat) -> [Gradient.Stop] {
        if settings.gradientReversed { return reversedStops(totalWidth: totalWidth) }
        let opacity = settings.gradientIntensity
        let total = max(totalWidth, 1)
        let side = max(total - notchWidth, 0) / 2
        let fade = side * CGFloat(1 - min(max(settings.gradientSolid, 0), 1))   // longueur du fondu (pt)
        let fadeFraction = Double(fade / total)
        guard fadeFraction > 0.0001 else {
            return [.init(color: .black.opacity(opacity), location: 0),
                    .init(color: .black.opacity(opacity), location: 1)]
        }

        let curve = max(settings.gradientCurve, 0.05)
        let steps = 16
        var left: [Gradient.Stop] = []
        for i in 0...steps {
            // x = 0 au bord extérieur, 1 là où commence la zone pleine
            let x = Double(i) / Double(steps)
            let distanceFromSolid = 1 - x
            let alpha = opacity * pow(1 - distanceFromSolid, curve)
            left.append(.init(color: .black.opacity(alpha), location: fadeFraction * x))
        }
        let right = left.reversed().map { Gradient.Stop(color: $0.color, location: 1 - $0.location) }
        return left + right
    }

    /// Sens inversé : noir plein aux extrémités de la bande, qui s'estompe en approchant de l'encoche.
    /// L'encoche elle-même reste cachée par l'île noire posée dessus.
    private func reversedStops(totalWidth: CGFloat) -> [Gradient.Stop] {
        let opacity = settings.gradientIntensity
        let total = max(totalWidth, 1)
        let side = max(total - notchWidth, 0) / 2
        let solidLen = side * CGFloat(min(max(settings.gradientSolid, 0), 1))
        let solidFraction = Double(solidLen / total)
        let sideFraction = Double(side / total)
        let curve = max(settings.gradientCurve, 0.05)
        let steps = 16
        var left: [Gradient.Stop] = [.init(color: .black.opacity(opacity), location: 0)]
        for i in 0...steps {
            // x = 0 à la fin de la zone pleine, 1 au bord de l'encoche
            let x = Double(i) / Double(steps)
            let alpha = opacity * pow(1 - x, curve)
            left.append(.init(color: .black.opacity(alpha), location: solidFraction + (sideFraction - solidFraction) * x))
        }
        let right = left.reversed().map { Gradient.Stop(color: $0.color, location: 1 - $0.location) }
        return left + right
    }
}

/// Dégradé vertical : noir en haut de l'écran sur toute la largeur, qui s'estompe vers le bas.
/// Mêmes réglages que le dégradé horizontal :
///  - Jusqu'où (`gradientReach`) : de la hauteur de la barre de menus seule jusqu'à 30 % de l'écran.
///  - Zone pleine (`gradientSolid`) : part de la bande qui reste noire avant le fondu.
///  - Échelle du fondu (`gradientCurve`) : forme de la transition.
///  - Opacité (`gradientIntensity`) : noir maximal.
struct VerticalGradientView: View {
    @ObservedObject var settings: AppSettings

    static func bandHeight(screenHeight: CGFloat, menuBarHeight: CGFloat, reach: Double) -> CGFloat {
        let extra = screenHeight * 0.3 * CGFloat(min(max(reach, 0), 1))
        return menuBarHeight + extra
    }

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    /// Sens inversé : transparent en haut, noir plein en bas de la bande.
    private var stops: [Gradient.Stop] {
        let normal = normalStops
        guard settings.gradientReversed else { return normal }
        return normal.reversed().map { Gradient.Stop(color: $0.color, location: 1 - $0.location) }
    }

    private var normalStops: [Gradient.Stop] {
        let opacity = settings.gradientIntensity
        let solid = min(max(settings.gradientSolid, 0), 1)
        guard solid < 0.999 else {
            return [.init(color: .black.opacity(opacity), location: 0),
                    .init(color: .black.opacity(opacity), location: 1)]
        }
        let curve = max(settings.gradientCurve, 0.05)
        let steps = 16
        var result: [Gradient.Stop] = [.init(color: .black.opacity(opacity), location: 0)]
        for i in 0...steps {
            // x = 1 au bas de la zone pleine, 0 au bas de la bande
            let progress = Double(i) / Double(steps)
            let x = 1 - progress
            let alpha = opacity * pow(x, curve)
            result.append(.init(color: .black.opacity(alpha), location: solid + (1 - solid) * progress))
        }
        return result
    }
}
