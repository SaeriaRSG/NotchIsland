import AppKit
import SwiftUI
import Combine

/// Gère, pour un écran, la fenêtre du dégradé et la fenêtre de l'île.
@MainActor
final class ScreenController: NSObject {
    let screen: NSScreen
    let geometry: NotchGeometry
    let model: IslandModel

    private let settings = AppSettings.shared
    private let gradientPanel: OverlayPanel
    private let islandPanel: OverlayPanel
    private var mouseTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init(screen: NSScreen, media: MediaMonitor, privacy: PrivacyMonitor, battery: BatteryMonitor, timer: TimerModel,
         hud: SystemHUDMonitor, airpods: AirPodsMonitor,
         calendar: CalendarMonitor, shelf: ShelfModel, status: SystemStatusMonitor,
         metrics: SystemMetricsMonitor) {
        let geometry = NotchGeometry(screen: screen)
        self.screen = screen
        self.geometry = geometry
        self.model = IslandModel(geometry: geometry, media: media, privacy: privacy, battery: battery, timer: timer,
                                 hud: hud, airpods: airpods,
                                 calendar: calendar, shelf: shelf, status: status, metrics: metrics)
        self.gradientPanel = OverlayPanel(fullScreenAuxiliary: false, hidesInMissionControl: true)
        self.islandPanel = OverlayPanel(fullScreenAuxiliary: true)
        super.init()

        let gradientHost = NSHostingView(rootView: BackdropView(settings: settings, geometry: geometry))
        gradientHost.sizingOptions = []
        gradientPanel.contentView = gradientHost

        let islandHost = FirstMouseHostingView(rootView: IslandView(model: model, media: media, privacy: privacy,
                                                                    battery: battery, timer: timer, settings: settings))
        islandHost.sizingOptions = []
        islandPanel.contentView = islandHost
        // Au-dessus de la barre de menus pour recouvrir l'encoche.
        islandPanel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)

        layout()

        settings.objectWillChange
            .debounce(for: .milliseconds(16), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.layout() }
            .store(in: &cancellables)

        // Barre de recherche : la fenêtre ne reçoit le clavier que le temps de la saisie.
        model.search.$isActive
            .removeDuplicates()
            .sink { [weak self] active in self?.setKeyboardFocus(active) }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: islandPanel)
            .sink { [weak self] _ in
                // Clic ailleurs ou autre app au premier plan : la recherche s'arrête et l'île se referme.
                guard let self, self.model.search.isActive else { return }
                self.model.collapse()
            }
            .store(in: &cancellables)

        let timer = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(mouseTick),
                          userInfo: nil, repeats: true)
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
    }

    func layout() {
        let frame = screen.frame

        // Fond de la barre de menus (dégradé, bord d'écran virtuel ou verre fumé)
        let style = settings.notchStyle
        if settings.gradientEnabled && style.usesBackdrop {
            var width = frame.width
            var height = geometry.menuBarHeight
            switch style {
            case .gradient:
                // Barre horizontale centrée sur l'encoche, qui s'étend vers les bords selon "Jusqu'où".
                width = GradientView.barWidth(screenWidth: frame.width, notchWidth: geometry.notchWidth,
                                              reach: settings.gradientReach)
            case .verticalGradient:
                // Toute la largeur ; "Jusqu'où" descend jusqu'à 30 % de la hauteur de l'écran.
                height = VerticalGradientView.bandHeight(screenHeight: frame.height,
                                                         menuBarHeight: geometry.menuBarHeight,
                                                         reach: settings.gradientReach)
            case .bezel:
                // Barre pleine + place pour les coins arrondis dessous.
                height += CGFloat(settings.bezelRadius)
            default:
                break
            }
            gradientPanel.setFrame(CGRect(x: frame.midX - width / 2, y: frame.maxY - height,
                                          width: width, height: height),
                                   display: true)
            switch settings.gradientPlacement {
            case .aboveWindows:
                // Juste sous la barre de menus : ses éléments restent visibles par-dessus le noir.
                gradientPanel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
            case .behindWindows:
                gradientPanel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            }
            gradientPanel.orderFrontRegardless()
        } else {
            gradientPanel.orderOut(nil)
        }

        // Île
        if settings.islandEnabled {
            let size = model.maxSize
            let window = CGSize(width: size.width + 40, height: size.height + 30)
            islandPanel.setFrame(CGRect(x: frame.midX - window.width / 2, y: frame.maxY - window.height,
                                        width: window.width, height: window.height),
                                 display: true)
            islandPanel.orderFrontRegardless()
            if !settings.showSearch { model.search.end() }
        } else {
            islandPanel.orderOut(nil)
            model.collapse()
        }
    }

    private func setKeyboardFocus(_ active: Bool) {
        if active {
            islandPanel.allowsKey = true
            islandPanel.makeKeyAndOrderFront(nil)
        } else {
            islandPanel.allowsKey = false
            guard islandPanel.isKeyWindow else { return }
            // Une fenêtre ne rend le clavier à l'app précédente qu'en quittant l'écran : on la retire
            // et on la remet dans le même tour de boucle, sans image intermédiaire.
            islandPanel.orderOut(nil)
            if settings.islandEnabled { islandPanel.orderFrontRegardless() }
        }
    }

    /// Les zones transparentes de la fenêtre laissent passer la souris ; seule l'île est interactive.
    @objc private func mouseTick() {
        guard settings.islandEnabled else { return }
        detectFileDrag()
        let location = NSEvent.mouseLocation
        // Écran sans encoche : île rangée tant que la souris ne touche pas le haut de l'écran.
        let touching = model.hidesUntilEdge && IslandModel.revealZone(screenFrame: screen.frame).contains(location)
        let onIsland = model.hitRects(screenFrame: screen.frame).contains { $0.contains(location) }
        model.handleEdge(touching: touching, inside: onIsland)
        let inside = onIsland && !model.isTuckedAway
        if islandPanel.ignoresMouseEvents == inside { islandPanel.ignoresMouseEvents = !inside }
        model.handleMouse(inside: inside)
    }

    /// Un glisser-déposer est en cours si le presse-papiers de glisser change pendant que le bouton est enfoncé.
    private var dragBaseline = NSPasteboard(name: .drag).changeCount

    private func detectFileDrag() {
        let shelf = model.shelf
        let buttonDown = NSEvent.pressedMouseButtons & 1 == 1
        let count = NSPasteboard(name: .drag).changeCount
        if !buttonDown {
            dragBaseline = count
            if shelf.isDragging { shelf.isDragging = false }
        } else if count != dragBaseline, !shelf.isDragging {
            let types = NSPasteboard(name: .drag).types ?? []
            if types.contains(.fileURL) { shelf.isDragging = true }
        }
    }

    func teardown() {
        mouseTimer?.invalidate()
        mouseTimer = nil
        cancellables.removeAll()
        gradientPanel.orderOut(nil)
        islandPanel.orderOut(nil)
        gradientPanel.close()
        islandPanel.close()
    }
}
