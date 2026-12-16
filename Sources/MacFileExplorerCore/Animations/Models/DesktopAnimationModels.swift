import CoreGraphics
import Foundation
import Observation

public extension Notification.Name {
    static let desktopAnimationsPreferencesDidChange = Notification.Name("com.macfileexplorer.desktopAnimations.preferencesDidChange")
}

/// Escenas atmosféricas disponibles para el modo de animaciones de escritorio.
public enum DesktopWeatherScene: String, CaseIterable, Identifiable, Codable, Sendable {
    case snow
    case rain
    case storm
    case leaves
    case petals
    case fireflies
    case meteors
    case mist
    case clouds
    case confetti
    case digitalRain
    case aurora
    case clearSky
    case aquarium
    case windowCat
    case fireworks
    case musicReactive

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .snow: return "snowflake"
        case .rain: return "cloud.rain.fill"
        case .storm: return "cloud.bolt.rain.fill"
        case .leaves: return "leaf.fill"
        case .petals: return "camera.macro"
        case .fireflies: return "sparkles"
        case .meteors: return "moon.stars.fill"
        case .mist: return "cloud.fog.fill"
        case .clouds: return "cloud.fill"
        case .confetti: return "party.popper.fill"
        case .digitalRain: return "chevron.left.forwardslash.chevron.right"
        case .aurora: return "rainbow"
        case .clearSky: return "sun.max.fill"
        case .aquarium: return "fish.fill"
        case .windowCat: return "cat.fill"
        case .fireworks: return "fireworks"
        case .musicReactive: return "waveform.path.ecg"
        }
    }

    public var accentColorHex: String {
        switch self {
        case .snow: return "#7DD3FC"
        case .rain: return "#38BDF8"
        case .storm: return "#6366F1"
        case .leaves: return "#F97316"
        case .petals: return "#F472B6"
        case .fireflies: return "#A3E635"
        case .meteors: return "#C084FC"
        case .mist: return "#94A3B8"
        case .clouds: return "#60A5FA"
        case .confetti: return "#FB7185"
        case .digitalRain: return "#22C55E"
        case .aurora: return "#2DD4BF"
        case .clearSky: return "#FACC15"
        case .aquarium: return "#06B6D4"
        case .windowCat: return "#F59E0B"
        case .fireworks: return "#EC4899"
        case .musicReactive: return "#8B5CF6"
        }
    }

    public var supportsWindowAccumulation: Bool {
        switch self {
        case .snow, .leaves, .petals, .confetti:
            return true
        case .rain, .storm, .fireflies, .meteors, .mist, .clouds, .digitalRain, .aurora, .clearSky, .aquarium, .windowCat, .fireworks, .musicReactive:
            return false
        }
    }

    public var supportsWindowCondensation: Bool {
        switch self {
        case .rain, .storm:
            return true
        default:
            return false
        }
    }

    public var supportsWindowSurfaceDeposits: Bool {
        supportsWindowAccumulation || supportsWindowCondensation
    }

    public var supportsWindowSplashes: Bool {
        switch self {
        case .rain, .storm, .digitalRain:
            return true
        case .snow, .leaves, .petals, .fireflies, .meteors, .mist, .clouds, .confetti, .aurora, .clearSky, .aquarium, .windowCat, .fireworks, .musicReactive:
            return false
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .snow:
            return loc.text(es: "Nieve", en: "Snow")
        case .rain:
            return loc.text(es: "Lluvia", en: "Rain")
        case .storm:
            return loc.text(es: "Tormenta", en: "Storm")
        case .leaves:
            return loc.text(es: "Hojas de otoño", en: "Autumn Leaves")
        case .petals:
            return loc.text(es: "Pétalos de cerezo", en: "Sakura Petals")
        case .fireflies:
            return loc.text(es: "Luciérnagas", en: "Fireflies")
        case .meteors:
            return loc.text(es: "Estrellas fugaces", en: "Meteors")
        case .mist:
            return loc.text(es: "Niebla", en: "Mist")
        case .clouds:
            return loc.text(es: "Nubes", en: "Clouds")
        case .confetti:
            return loc.text(es: "Confeti", en: "Confetti")
        case .digitalRain:
            return loc.text(es: "Lluvia digital", en: "Matrix Rain")
        case .aurora:
            return loc.text(es: "Aurora boreal", en: "Aurora")
        case .clearSky:
            return loc.text(es: "Cielo despejado", en: "Clear Sky")
        case .aquarium:
            return loc.text(es: "Acuario", en: "Aquarium")
        case .windowCat:
            return loc.text(es: "Gato en ventanas", en: "Window Cat")
        case .fireworks:
            return loc.text(es: "Fuegos artificiales", en: "Fireworks")
        case .musicReactive:
            return loc.text(es: "Reactivo a la música", en: "Music-Reactive")
        }
    }

    @MainActor
    public func localizedSubtitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .snow:
            return loc.text(
                es: "Copos suaves que se acumulan sobre tus ventanas y el borde inferior.",
                en: "Gentle snowflakes that drift and settle on your windows and screen bottom."
            )
        case .rain:
            return loc.text(
                es: "Gotas de lluvia relajantes que salpican al golpear tus ventanas.",
                en: "Relaxing raindrops that splash as they hit your window edges."
            )
        case .storm:
            return loc.text(
                es: "Lluvia intensa con viento y destellos ocasionales de relámpagos.",
                en: "Wind-swept rain with occasional soft lightning flashes."
            )
        case .leaves:
            return loc.text(
                es: "Hojas cálidas de otoño planeando con la brisa y apoyándose en las ventanas.",
                en: "Warm autumn leaves gliding on the breeze and settling on windows."
            )
        case .petals:
            return loc.text(
                es: "Pétalos rosados de sakura cayendo con movimiento suave y delicado.",
                en: "Delicate pink sakura petals drifting softly across your screen."
            )
        case .fireflies:
            return loc.text(
                es: "Pequeñas luces cálidas flotando lentamente en un ambiente nocturno.",
                en: "Warm glowing fireflies drifting peacefully across your desktop."
            )
        case .meteors:
            return loc.text(
                es: "Estrellas fugaces y meteoritos que a veces impactan en tus ventanas o el monitor dejando grietas.",
                en: "Glowing shooting stars and meteors that occasionally strike your windows or screen glass."
            )
        case .mist:
            return loc.text(
                es: "Capas suaves de neblina deslizándose con calma por la pantalla.",
                en: "Soft atmospheric mist ribbons drifting calmly across the screen."
            )
        case .clouds:
            return loc.text(
                es: "Nubes livianas cruzando suavemente la parte superior del escritorio.",
                en: "Light, fluffy clouds floating gently across the top of your screen."
            )
        case .confetti:
            return loc.text(
                es: "Papelitos festivos de colores cayendo y acumulándose con alegría.",
                en: "Festive colorful confetti fluttering down and piling up joyfully."
            )
        case .digitalRain:
            return loc.text(
                es: "Cascadas de símbolos verdes luminosos al estilo lluvia digital.",
                en: "Cascading glowing green glyphs inspired by classic digital rain."
            )
        case .aurora:
            return loc.text(
                es: "Velos luminosos de aurora boreal ondulando en tonos polares.",
                en: "Luminous northern lights shimmering smoothly across your display."
            )
        case .clearSky:
            return loc.text(
                es: "Destellos sutiles de sol y motas cálidas de luz flotando en el aire.",
                en: "Subtle sunlit glints and warm floating dust motes in clear air."
            )
        case .aquarium:
            return loc.text(
                es: "Peces tropicales nadando por tu escritorio con burbujas ascendentes.",
                en: "Tropical fish swimming across your desktop with rising air bubbles."
            )
        case .windowCat:
            return loc.text(
                es: "Gatitos curiosos paseando sobre tus ventanas y dejando huellitas.",
                en: "Playful cats strolling along your windows and leaving soft pawprints."
            )
        case .fireworks:
            return loc.text(
                es: "Estallidos luminosos de fuegos artificiales en colores vibrantes.",
                en: "Vibrant bursts of fireworks sparkling across your screen."
            )
        case .musicReactive:
            return loc.text(
                es: "Notas musicales y destellos que pulsan al ritmo de tu música.",
                en: "Musical notes and neon pulses dancing to the beat."
            )
        }
    }

    @MainActor
    public func localizedCursorEffectDescription(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .snow:
            return loc.text(
                es: "El puntero deja una estela de cristales helados y barre la nieve acumulada.",
                en: "Your cursor leaves a frosty crystal trail and brushes snow drifts aside."
            )
        case .rain:
            return loc.text(
                es: "El puntero genera pequeñas ondas de agua y desvía las gotas cercanas.",
                en: "Your cursor ripples like water and gently deflects nearby raindrops."
            )
        case .storm:
            return loc.text(
                es: "El puntero chispea con energía eléctrica y agita la lluvia al moverse.",
                en: "Your cursor sparks with tiny electric arcs and stirs the storm rain."
            )
        case .leaves:
            return loc.text(
                es: "Al mover el mouse creás una brisa que remolina y barre las hojas caídas.",
                en: "Moving the mouse creates a breeze that swirls and sweeps fallen leaves."
            )
        case .petals:
            return loc.text(
                es: "El puntero desprende pétalos rosados que flotan suavemente detrás del cursor.",
                en: "Your cursor releases soft pink petals that swirl gently in its wake."
            )
        case .fireflies:
            return loc.text(
                es: "Las luciérnagas brillan con más fuerza y siguen suavemente el rastro del mouse.",
                en: "Fireflies glow brighter and playfully drift along your cursor's trail."
            )
        case .meteors:
            return loc.text(
                es: "El puntero dibuja una estela de polvo estelar brillante al deslizarse.",
                en: "Your cursor paints a shimmering trail of stardust as it glides."
            )
        case .mist:
            return loc.text(
                es: "El cursor despeja suavemente la niebla y deja volutas luminosas al pasar.",
                en: "Your cursor gently parts the mist and leaves soft swirling wisps behind."
            )
        case .clouds:
            return loc.text(
                es: "El puntero deja pequeños copos de vapor y empuja suavemente las nubes.",
                en: "Your cursor leaves soft puffs of vapor and gently nudges passing clouds."
            )
        case .confetti:
            return loc.text(
                es: "El mouse lanza chispas de colores y revuelve el confeti acumulado.",
                en: "Your mouse bursts colorful sparkles and scatters piled-up confetti."
            )
        case .digitalRain:
            return loc.text(
                es: "El cursor deja un rastro de caracteres verdes brillantes estilo Matrix.",
                en: "Your cursor leaves a glowing trail of Matrix-style green glyphs."
            )
        case .aurora:
            return loc.text(
                es: "El puntero pinta una cinta iridiscente de luz polar en movimiento.",
                en: "Your cursor weaves a glowing ribbon of northern-lights color."
            )
        case .clearSky:
            return loc.text(
                es: "El cursor deja un brillo solar dorado y sutiles destellos cálidos.",
                en: "Your cursor leaves a warm golden sunbeam glint and soft sparkles."
            )
        case .aquarium:
            return loc.text(
                es: "El puntero suelta burbujas de aire que suben suavemente.",
                en: "Your cursor releases rising underwater air bubbles."
            )
        case .windowCat:
            return loc.text(
                es: "El puntero deja pequeñas huellitas y chispas que atraen a los gatos.",
                en: "Your cursor leaves tiny pawprints and sparkles for the cats to chase."
            )
        case .fireworks:
            return loc.text(
                es: "Al mover el mouse lanzás chispas brillantes de bengala.",
                en: "Moving the mouse trails bright sparkler embers."
            )
        case .musicReactive:
            return loc.text(
                es: "El cursor irradia pulsos neón sincronizados.",
                en: "Your cursor radiates glowing neon beat pulses."
            )
        }
    }
}

/// Nivel de intensidad general de las partículas en pantalla.
public enum DesktopAnimationIntensity: String, CaseIterable, Identifiable, Codable, Sendable {
    case light
    case cozy
    case intense

    public var id: String { rawValue }

    public var spawnRateMultiplier: Double {
        switch self {
        case .light: return 0.55
        case .cozy: return 1.0
        case .intense: return 1.75
        }
    }

    public var maxParticles: Int {
        switch self {
        case .light: return 110
        case .cozy: return 220
        case .intense: return 380
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .light:
            return loc.text(es: "Suave", en: "Light")
        case .cozy:
            return loc.text(es: "Acogedora", en: "Cozy")
        case .intense:
            return loc.text(es: "Intensa", en: "Intense")
        }
    }
}

/// Paleta de colores para la guirnalda de luces en el borde superior de la pantalla.
public enum DesktopStringLightsPalette: String, CaseIterable, Identifiable, Codable, Sendable {
    case classicHoliday
    case warmWhite
    case iceBlue
    case sakuraPink

    public var id: String { rawValue }

    public var rgbColors: [(CGFloat, CGFloat, CGFloat)] {
        switch self {
        case .classicHoliday:
            return [
                (0.96, 0.26, 0.24),
                (0.22, 0.78, 0.42),
                (0.99, 0.78, 0.22),
                (0.24, 0.62, 0.98)
            ]
        case .warmWhite:
            return [
                (1.00, 0.93, 0.76),
                (0.99, 0.86, 0.62),
                (1.00, 0.96, 0.86),
                (0.96, 0.80, 0.54)
            ]
        case .iceBlue:
            return [
                (0.56, 0.85, 1.00),
                (0.84, 0.95, 1.00),
                (0.36, 0.70, 0.98),
                (0.72, 0.90, 1.00)
            ]
        case .sakuraPink:
            return [
                (0.98, 0.64, 0.78),
                (1.00, 0.82, 0.88),
                (0.95, 0.48, 0.68),
                (1.00, 0.91, 0.94)
            ]
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .classicHoliday:
            return loc.text(es: "Festivas clásicas", en: "Classic Holiday")
        case .warmWhite:
            return loc.text(es: "Blanco cálido", en: "Warm White")
        case .iceBlue:
            return loc.text(es: "Azul glaciar", en: "Ice Blue")
        case .sakuraPink:
            return loc.text(es: "Rosa sakura", en: "Sakura Pink")
        }
    }
}

/// Capa de profundidad donde se dibujan las animaciones respecto a las ventanas.
public enum DesktopAnimationLayerMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case overWindows
    case behindActiveWindow

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .overWindows:
            return loc.text(es: "Delante de las ventanas", en: "Over Windows")
        case .behindActiveWindow:
            return loc.text(es: "Detrás de la ventana activa", en: "Behind Active Window")
        }
    }
}

/// Adornos decorativos interactivos que pueden colocarse en el borde inferior del escritorio.
public enum DesktopAnimationToyKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case pineTree
    case cabin
    case lantern
    case fox
    case snowman
    case cargoShip

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .pineTree: return "tree.fill"
        case .cabin: return "house.fill"
        case .lantern: return "lamp.table.fill"
        case .fox: return "pawprint.fill"
        case .snowman: return "snowflake.circle.fill"
        case .cargoShip: return "ferry.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .pineTree:
            return loc.text(es: "Pino nevado", en: "Pine Tree")
        case .cabin:
            return loc.text(es: "Cabaña acogedora", en: "Cozy Cabin")
        case .lantern:
            return loc.text(es: "Farol cálido", en: "Warm Lantern")
        case .fox:
            return loc.text(es: "Zorro tranquilo", en: "Sleepy Fox")
        case .snowman:
            return loc.text(es: "Muñeco de nieve", en: "Snowman")
        case .cargoShip:
            return loc.text(es: "Barco de contenedores", en: "Container Ship")
        }
    }

    @MainActor
    public func localizedDescription(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .pineTree:
            return loc.text(
                es: "Un pino invernal que se balancea al pasar el mouse y sacude copos y brillos.",
                en: "A winter pine tree that sways and shakes off snow & sparkles when brushed."
            )
        case .cabin:
            return loc.text(
                es: "Una cabaña con chimenea que aviva sus luces y lanza aros de humo al pasar el cursor.",
                en: "A cozy cabin whose windows glow brighter and chimney puffs smoke when brushed."
            )
        case .lantern:
            return loc.text(
                es: "Un farol colgante que oscila como péndulo y suelta chispas doradas al rozarlo.",
                en: "A hanging lantern that swings like a pendulum and releases warm sparks on touch."
            )
        case .fox:
            return loc.text(
                es: "Un zorrito curioso que camina por la pantalla y salta cuando acercás el mouse.",
                en: "A curious little fox that trots along the edge and hops playfully from your cursor."
            )
        case .snowman:
            return loc.text(
                es: "Un muñeco de nieve que se tambalea y suelta copitos cada vez que lo rozás.",
                en: "A cheerful snowman that wobbles on a spring and sheds snowflakes when brushed."
            )
        case .cargoShip:
            return loc.text(
                es: "Un buque con contenedores apilados: pasá despacio para arrastrarlos, rápido para volarlos o fuerte para romperlos.",
                en: "A cargo ship stacked with containers: glide slowly to drag them, swipe to knock them, or slash fast to smash them open."
            )
        }
    }
}

/// Estilo de efecto visual para las animaciones independientes del cursor del mouse.
public enum DesktopCursorEffectStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case followWeather
    case snow
    case rain
    case storm
    case leaves
    case petals
    case fireflies
    case meteors
    case mist
    case confetti
    case digitalRain
    case aurora
    case formula1Sparks
    case starlight

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .followWeather: return "cloud.sun.fill"
        case .snow: return "snowflake"
        case .rain: return "drop.fill"
        case .storm: return "bolt.fill"
        case .leaves: return "leaf.fill"
        case .petals: return "camera.macro"
        case .fireflies: return "sparkles"
        case .meteors: return "moon.stars.fill"
        case .mist: return "cloud.fog.fill"
        case .confetti: return "party.popper.fill"
        case .digitalRain: return "chevron.left.forwardslash.chevron.right"
        case .aurora: return "rainbow"
        case .formula1Sparks: return "flag.checkered"
        case .starlight: return "star.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .followWeather: return loc.text(es: "Seguir el clima activo", en: "Follow Active Weather")
        case .snow: return loc.text(es: "Copos y cristales de hielo", en: "Snow & Ice Crystals")
        case .rain: return loc.text(es: "Gotas y ondas de lluvia", en: "Rain Droplets & Ripples")
        case .storm: return loc.text(es: "Chispas eléctricas de tormenta", en: "Electric Storm Sparks")
        case .leaves: return loc.text(es: "Hojas de otoño", en: "Autumn Leaves")
        case .petals: return loc.text(es: "Pétalos de cerezo", en: "Sakura Petals")
        case .fireflies: return loc.text(es: "Luciérnagas orbitando el cursor", en: "Orbiting Fireflies")
        case .meteors: return loc.text(es: "Estela de polvo estelar", en: "Stardust Comet Trail")
        case .mist: return loc.text(es: "Vapor y bruma etérea", en: "Ethereal Vapor Wisps")
        case .confetti: return loc.text(es: "Confeti multicolor", en: "Multicolor Confetti")
        case .digitalRain: return loc.text(es: "Glifos Matrix", en: "Matrix Glyphs")
        case .aurora: return loc.text(es: "Destellos aurora boreal", en: "Aurora Iridescence")
        case .formula1Sparks: return loc.text(es: "Chispas de titanio F1", en: "F1 Titanium Sparks")
        case .starlight: return loc.text(es: "Destellos estelares", en: "Starlight Glints")
        }
    }
}

/// Esquemas de colores icónicos de escuderías de Fórmula 1 para los monoplazas en pantalla.
public enum Formula1Livery: Int, CaseIterable, Sendable {
    case ferrari
    case redBull
    case mercedes
    case mclaren
    case astonMartin
    case alpine
    case williams

    public var primaryRGB: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .ferrari:     return (0.863, 0.000, 0.000) // #DC0000
        case .redBull:     return (0.114, 0.306, 0.847) // #1D4ED8
        case .mercedes:    return (0.796, 0.835, 0.882) // #CBD5E1
        case .mclaren:     return (1.000, 0.502, 0.000) // #FF8000
        case .astonMartin: return (0.000, 0.435, 0.384) // #006F62
        case .alpine:      return (0.000, 0.565, 1.000) // #0090FF
        case .williams:    return (0.000, 0.353, 1.000) // #005AFF
        }
    }

    public var accentRGB: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .ferrari:     return (0.980, 0.800, 0.082) // #FACC15
        case .redBull:     return (0.980, 0.800, 0.082) // #FACC15
        case .mercedes:    return (0.000, 0.824, 0.745) // #00D2BE
        case .mclaren:     return (0.118, 0.161, 0.231) // #1E293B
        case .astonMartin: return (0.745, 0.949, 0.392) // #BEF264
        case .alpine:      return (0.957, 0.447, 0.714) // #F472B6
        case .williams:    return (0.220, 0.741, 0.973) // #38BDF8
        }
    }

    public var helmetRGB: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .ferrari:     return (0.98, 0.84, 0.16)
        case .redBull:     return (0.95, 0.96, 0.98)
        case .mercedes:    return (0.12, 0.92, 0.82)
        case .mclaren:     return (0.98, 0.82, 0.18)
        case .astonMartin: return (0.85, 0.98, 0.32)
        case .alpine:      return (0.98, 0.48, 0.76)
        case .williams:    return (0.92, 0.96, 1.00)
        }
    }

    public var tyreRingRGB: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .ferrari, .alpine:         return (0.94, 0.18, 0.22)
        case .redBull, .mclaren:        return (0.98, 0.80, 0.14)
        case .mercedes, .williams:      return (0.92, 0.94, 0.97)
        case .astonMartin:              return (0.24, 0.86, 0.46)
        }
    }
}

/// Preferencias reactivas y persistentes del módulo **Animations** (efectos atmosféricos en el escritorio).
@MainActor
@Observable
public final class DesktopAnimationsPreferences {
    public static let shared = DesktopAnimationsPreferences()

    private let defaults: UserDefaults
    private var isBootstrapping = false
    private var isBatchUpdating = false

    private enum Keys {
        static let isEnabled = "com.macfileexplorer.desktopAnimations.isEnabled"
        static let isPaused = "com.macfileexplorer.desktopAnimations.isPaused"
        static let weatherEnabled = "com.macfileexplorer.desktopAnimations.weatherEnabled"
        static let weatherScene = "com.macfileexplorer.desktopAnimations.weatherScene"
        static let intensity = "com.macfileexplorer.desktopAnimations.intensity"
        static let densityScale = "com.macfileexplorer.desktopAnimations.densityScale"
        static let speedScale = "com.macfileexplorer.desktopAnimations.speedScale"
        static let windStrength = "com.macfileexplorer.desktopAnimations.windStrength"
        static let particleSizeScale = "com.macfileexplorer.desktopAnimations.particleSizeScale"
        static let accumulateOnWindows = "com.macfileexplorer.desktopAnimations.accumulateOnWindows"
        static let accumulateAtScreenBottom = "com.macfileexplorer.desktopAnimations.accumulateAtScreenBottom"
        static let maxDriftHeight = "com.macfileexplorer.desktopAnimations.maxDriftHeight"
        static let reactToWindowShake = "com.macfileexplorer.desktopAnimations.reactToWindowShake"
        static let cursorAnimationEnabled = "com.macfileexplorer.desktopAnimations.cursorAnimationEnabled"
        static let cursorEffectStyle = "com.macfileexplorer.desktopAnimations.cursorEffectStyle"
        static let cursorTrailIntensity = "com.macfileexplorer.desktopAnimations.cursorTrailIntensity"
        static let brushDriftsWithMouse = "com.macfileexplorer.desktopAnimations.brushDriftsWithMouse"
        static let stringLightsEnabled = "com.macfileexplorer.desktopAnimations.stringLightsEnabled"
        static let stringLightsPalette = "com.macfileexplorer.desktopAnimations.stringLightsPalette"
        static let layerMode = "com.macfileexplorer.desktopAnimations.layerMode"
        static let timeOfDayColorTint = "com.macfileexplorer.desktopAnimations.timeOfDayColorTint"
        static let showOnAllMonitors = "com.macfileexplorer.desktopAnimations.showOnAllMonitors"
        static let pauseInFullScreen = "com.macfileexplorer.desktopAnimations.pauseInFullScreen"
        static let desktopToysEnabled = "com.macfileexplorer.desktopAnimations.desktopToysEnabled"
        static let enabledToys = "com.macfileexplorer.desktopAnimations.enabledToys"
        static let desktopToysMonitorDisplayID = "com.macfileexplorer.desktopAnimations.desktopToysMonitorDisplayID"
        static let isFormula1Enabled = "com.macfileexplorer.desktopAnimations.isFormula1Enabled"
        static let formula1CarsOnWindows = "com.macfileexplorer.desktopAnimations.formula1CarsOnWindows"
        static let formula1CarsAtBottom = "com.macfileexplorer.desktopAnimations.formula1CarsAtBottom"
        static let formula1CarCount = "com.macfileexplorer.desktopAnimations.formula1CarCount"
        static let formula1SpeedScale = "com.macfileexplorer.desktopAnimations.formula1SpeedScale"
        static let formula1ShowSparks = "com.macfileexplorer.desktopAnimations.formula1ShowSparks"
    }

    public var isEnabled: Bool {
        didSet {
            guard !isBootstrapping, isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Keys.isEnabled)
            notifyDidChange()
        }
    }

    public var isPaused: Bool {
        didSet {
            guard !isBootstrapping, isPaused != oldValue else { return }
            defaults.set(isPaused, forKey: Keys.isPaused)
            notifyDidChange()
        }
    }

    public var weatherEnabled: Bool {
        didSet {
            guard !isBootstrapping, weatherEnabled != oldValue else { return }
            defaults.set(weatherEnabled, forKey: Keys.weatherEnabled)
            if weatherEnabled && !isEnabled && !isBatchUpdating {
                isEnabled = true
            } else {
                notifyDidChange()
            }
        }
    }

    public var weatherScene: DesktopWeatherScene {
        didSet {
            guard !isBootstrapping, weatherScene != oldValue else { return }
            defaults.set(weatherScene.rawValue, forKey: Keys.weatherScene)
            notifyDidChange()
        }
    }

    public var intensity: DesktopAnimationIntensity {
        didSet {
            guard !isBootstrapping, intensity != oldValue else { return }
            defaults.set(intensity.rawValue, forKey: Keys.intensity)
            notifyDidChange()
        }
    }

    public var densityScale: Double {
        didSet {
            let clamped = Self.clamp(densityScale, min: 0.3, max: 2.0)
            if clamped != densityScale { densityScale = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.densityScale)
            notifyDidChange()
        }
    }

    public var speedScale: Double {
        didSet {
            let clamped = Self.clamp(speedScale, min: 0.4, max: 2.0)
            if clamped != speedScale { speedScale = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.speedScale)
            notifyDidChange()
        }
    }

    public var windStrength: Double {
        didSet {
            let clamped = Self.clamp(windStrength, min: -1.0, max: 1.0)
            if clamped != windStrength { windStrength = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.windStrength)
            notifyDidChange()
        }
    }

    public var particleSizeScale: Double {
        didSet {
            let clamped = Self.clamp(particleSizeScale, min: 0.6, max: 1.6)
            if clamped != particleSizeScale { particleSizeScale = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.particleSizeScale)
            notifyDidChange()
        }
    }

    public var accumulateOnWindows: Bool {
        didSet {
            guard !isBootstrapping, accumulateOnWindows != oldValue else { return }
            defaults.set(accumulateOnWindows, forKey: Keys.accumulateOnWindows)
            notifyDidChange()
        }
    }

    public var accumulateAtScreenBottom: Bool {
        didSet {
            guard !isBootstrapping, accumulateAtScreenBottom != oldValue else { return }
            defaults.set(accumulateAtScreenBottom, forKey: Keys.accumulateAtScreenBottom)
            notifyDidChange()
        }
    }

    public var maxDriftHeight: Double {
        didSet {
            let clamped = Self.clamp(maxDriftHeight, min: 10.0, max: 54.0)
            if clamped != maxDriftHeight { maxDriftHeight = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.maxDriftHeight)
            notifyDidChange()
        }
    }

    public var reactToWindowShake: Bool {
        didSet {
            guard !isBootstrapping, reactToWindowShake != oldValue else { return }
            defaults.set(reactToWindowShake, forKey: Keys.reactToWindowShake)
            notifyDidChange()
        }
    }

    public var cursorAnimationEnabled: Bool {
        didSet {
            guard !isBootstrapping, cursorAnimationEnabled != oldValue else { return }
            defaults.set(cursorAnimationEnabled, forKey: Keys.cursorAnimationEnabled)
            if cursorAnimationEnabled && !isEnabled && !isBatchUpdating {
                isEnabled = true
            } else {
                notifyDidChange()
            }
        }
    }

    public var cursorEffectStyle: DesktopCursorEffectStyle {
        didSet {
            guard !isBootstrapping, cursorEffectStyle != oldValue else { return }
            defaults.set(cursorEffectStyle.rawValue, forKey: Keys.cursorEffectStyle)
            notifyDidChange()
        }
    }

    public var cursorTrailIntensity: Double {
        didSet {
            let clamped = Self.clamp(cursorTrailIntensity, min: 0.3, max: 2.0)
            if clamped != cursorTrailIntensity { cursorTrailIntensity = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.cursorTrailIntensity)
            notifyDidChange()
        }
    }

    public var brushDriftsWithMouse: Bool {
        didSet {
            guard !isBootstrapping, brushDriftsWithMouse != oldValue else { return }
            defaults.set(brushDriftsWithMouse, forKey: Keys.brushDriftsWithMouse)
            notifyDidChange()
        }
    }

    public var stringLightsEnabled: Bool {
        didSet {
            guard !isBootstrapping, stringLightsEnabled != oldValue else { return }
            defaults.set(stringLightsEnabled, forKey: Keys.stringLightsEnabled)
            if stringLightsEnabled && !isEnabled && !isBatchUpdating {
                isEnabled = true
            } else {
                notifyDidChange()
            }
        }
    }

    public var stringLightsPalette: DesktopStringLightsPalette {
        didSet {
            guard !isBootstrapping, stringLightsPalette != oldValue else { return }
            defaults.set(stringLightsPalette.rawValue, forKey: Keys.stringLightsPalette)
            notifyDidChange()
        }
    }

    public var layerMode: DesktopAnimationLayerMode {
        didSet {
            guard !isBootstrapping, layerMode != oldValue else { return }
            defaults.set(layerMode.rawValue, forKey: Keys.layerMode)
            notifyDidChange()
        }
    }

    public var timeOfDayColorTint: Bool {
        didSet {
            guard !isBootstrapping, timeOfDayColorTint != oldValue else { return }
            defaults.set(timeOfDayColorTint, forKey: Keys.timeOfDayColorTint)
            notifyDidChange()
        }
    }

    public var showOnAllMonitors: Bool {
        didSet {
            guard !isBootstrapping, showOnAllMonitors != oldValue else { return }
            defaults.set(showOnAllMonitors, forKey: Keys.showOnAllMonitors)
            notifyDidChange()
        }
    }

    public var pauseInFullScreen: Bool {
        didSet {
            guard !isBootstrapping, pauseInFullScreen != oldValue else { return }
            defaults.set(pauseInFullScreen, forKey: Keys.pauseInFullScreen)
            notifyDidChange()
        }
    }

    public var desktopToysEnabled: Bool {
        didSet {
            guard !isBootstrapping, desktopToysEnabled != oldValue else { return }
            defaults.set(desktopToysEnabled, forKey: Keys.desktopToysEnabled)
            if desktopToysEnabled && !isEnabled && !isBatchUpdating {
                isEnabled = true
            } else {
                notifyDidChange()
            }
        }
    }

    public var enabledToys: Set<DesktopAnimationToyKind> {
        didSet {
            guard !isBootstrapping, enabledToys != oldValue else { return }
            let encoded = enabledToys.map(\.rawValue).sorted()
            defaults.set(encoded, forKey: Keys.enabledToys)
            notifyDidChange()
        }
    }

    /// Posición horizontal normalizada (0.03...0.97) personalizada por el usuario al arrastrar cada Toy con botón derecho.
    public func normalizedXPosition(for kind: DesktopAnimationToyKind) -> CGFloat? {
        let key = "com.macfileexplorer.desktopAnimations.toyPos.\(kind.rawValue)"
        guard defaults.object(forKey: key) != nil else { return nil }
        return CGFloat(max(0.03, min(0.97, defaults.double(forKey: key))))
    }

    public func setNormalizedXPosition(_ normX: CGFloat, for kind: DesktopAnimationToyKind) {
        let key = "com.macfileexplorer.desktopAnimations.toyPos.\(kind.rawValue)"
        defaults.set(Double(max(0.03, min(0.97, normX))), forKey: key)
    }

    /// `0` = todos los monitores activos; cualquier `CGDirectDisplayID` (> 0) = solo ese monitor.
    public var desktopToysMonitorDisplayID: UInt32 {
        didSet {
            guard !isBootstrapping, desktopToysMonitorDisplayID != oldValue else { return }
            defaults.set(Int(desktopToysMonitorDisplayID), forKey: Keys.desktopToysMonitorDisplayID)
            notifyDidChange()
        }
    }

    public var isFormula1Enabled: Bool {
        didSet {
            guard !isBootstrapping, isFormula1Enabled != oldValue else { return }
            defaults.set(isFormula1Enabled, forKey: Keys.isFormula1Enabled)
            if isFormula1Enabled && !isEnabled && !isBatchUpdating {
                isEnabled = true
            } else {
                notifyDidChange()
            }
        }
    }

    public var formula1CarsOnWindows: Bool {
        didSet {
            guard !isBootstrapping, formula1CarsOnWindows != oldValue else { return }
            defaults.set(formula1CarsOnWindows, forKey: Keys.formula1CarsOnWindows)
            notifyDidChange()
        }
    }

    public var formula1CarsAtBottom: Bool {
        didSet {
            guard !isBootstrapping, formula1CarsAtBottom != oldValue else { return }
            defaults.set(formula1CarsAtBottom, forKey: Keys.formula1CarsAtBottom)
            notifyDidChange()
        }
    }

    public var formula1CarCount: Int {
        didSet {
            let clamped = Swift.min(Swift.max(formula1CarCount, 1), 10)
            if clamped != formula1CarCount { formula1CarCount = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.formula1CarCount)
            notifyDidChange()
        }
    }

    public var formula1SpeedScale: Double {
        didSet {
            let clamped = Self.clamp(formula1SpeedScale, min: 0.5, max: 2.0)
            if clamped != formula1SpeedScale { formula1SpeedScale = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.formula1SpeedScale)
            notifyDidChange()
        }
    }

    public var formula1ShowSparks: Bool {
        didSet {
            guard !isBootstrapping, formula1ShowSparks != oldValue else { return }
            defaults.set(formula1ShowSparks, forKey: Keys.formula1ShowSparks)
            notifyDidChange()
        }
    }

    public var hasAnyActiveModule: Bool {
        weatherEnabled
            || cursorAnimationEnabled
            || stringLightsEnabled
            || (desktopToysEnabled && !enabledToys.isEmpty)
            || isFormula1Enabled
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isBootstrapping = true

        self.isEnabled = defaults.object(forKey: Keys.isEnabled) as? Bool ?? false
        self.isPaused = defaults.object(forKey: Keys.isPaused) as? Bool ?? false
        self.weatherEnabled = defaults.object(forKey: Keys.weatherEnabled) as? Bool ?? true
        self.weatherScene = defaults.string(forKey: Keys.weatherScene)
            .flatMap(DesktopWeatherScene.init(rawValue:)) ?? .snow
        self.intensity = defaults.string(forKey: Keys.intensity)
            .flatMap(DesktopAnimationIntensity.init(rawValue:)) ?? .cozy
        self.densityScale = Self.clamp(
            defaults.object(forKey: Keys.densityScale) as? Double ?? 1.0,
            min: 0.3,
            max: 2.0
        )
        self.speedScale = Self.clamp(
            defaults.object(forKey: Keys.speedScale) as? Double ?? 1.0,
            min: 0.4,
            max: 2.0
        )
        self.windStrength = Self.clamp(
            defaults.object(forKey: Keys.windStrength) as? Double ?? 0.18,
            min: -1.0,
            max: 1.0
        )
        self.particleSizeScale = Self.clamp(
            defaults.object(forKey: Keys.particleSizeScale) as? Double ?? 1.0,
            min: 0.6,
            max: 1.6
        )
        self.accumulateOnWindows = defaults.object(forKey: Keys.accumulateOnWindows) as? Bool ?? true
        self.accumulateAtScreenBottom = defaults.object(forKey: Keys.accumulateAtScreenBottom) as? Bool ?? true
        self.maxDriftHeight = Self.clamp(
            defaults.object(forKey: Keys.maxDriftHeight) as? Double ?? 28.0,
            min: 10.0,
            max: 54.0
        )
        self.reactToWindowShake = defaults.object(forKey: Keys.reactToWindowShake) as? Bool ?? true
        self.cursorAnimationEnabled = defaults.object(forKey: Keys.cursorAnimationEnabled) as? Bool ?? true
        self.cursorEffectStyle = defaults.string(forKey: Keys.cursorEffectStyle)
            .flatMap(DesktopCursorEffectStyle.init(rawValue:)) ?? .followWeather
        self.cursorTrailIntensity = Self.clamp(
            defaults.object(forKey: Keys.cursorTrailIntensity) as? Double ?? 1.0,
            min: 0.3,
            max: 2.0
        )
        self.brushDriftsWithMouse = defaults.object(forKey: Keys.brushDriftsWithMouse) as? Bool ?? true
        self.stringLightsEnabled = defaults.object(forKey: Keys.stringLightsEnabled) as? Bool ?? false
        self.stringLightsPalette = defaults.string(forKey: Keys.stringLightsPalette)
            .flatMap(DesktopStringLightsPalette.init(rawValue:)) ?? .classicHoliday
        self.layerMode = defaults.string(forKey: Keys.layerMode)
            .flatMap(DesktopAnimationLayerMode.init(rawValue:)) ?? .overWindows
        self.timeOfDayColorTint = defaults.object(forKey: Keys.timeOfDayColorTint) as? Bool ?? true
        self.showOnAllMonitors = defaults.object(forKey: Keys.showOnAllMonitors) as? Bool ?? true
        self.pauseInFullScreen = defaults.object(forKey: Keys.pauseInFullScreen) as? Bool ?? true

        let initialEnabledToys: Set<DesktopAnimationToyKind>
        if let rawToys = defaults.stringArray(forKey: Keys.enabledToys) {
            initialEnabledToys = Set(rawToys.compactMap(DesktopAnimationToyKind.init(rawValue:)))
        } else {
            initialEnabledToys = []
        }
        self.enabledToys = initialEnabledToys
        if let savedToysEnabled = defaults.object(forKey: Keys.desktopToysEnabled) as? Bool {
            self.desktopToysEnabled = savedToysEnabled
        } else {
            self.desktopToysEnabled = !initialEnabledToys.isEmpty
        }
        let savedToysMonitor = defaults.object(forKey: Keys.desktopToysMonitorDisplayID) as? Int ?? 0
        self.desktopToysMonitorDisplayID = savedToysMonitor > 0 ? UInt32(savedToysMonitor) : 0

        self.isFormula1Enabled = defaults.object(forKey: Keys.isFormula1Enabled) as? Bool ?? false
        self.formula1CarsOnWindows = defaults.object(forKey: Keys.formula1CarsOnWindows) as? Bool ?? true
        self.formula1CarsAtBottom = defaults.object(forKey: Keys.formula1CarsAtBottom) as? Bool ?? true
        let rawCarCount = defaults.object(forKey: Keys.formula1CarCount) as? Int ?? 4
        self.formula1CarCount = Swift.min(Swift.max(rawCarCount, 1), 10)
        self.formula1SpeedScale = Self.clamp(
            defaults.object(forKey: Keys.formula1SpeedScale) as? Double ?? 1.0,
            min: 0.5,
            max: 2.0
        )
        self.formula1ShowSparks = defaults.object(forKey: Keys.formula1ShowSparks) as? Bool ?? true

        self.isBootstrapping = false
    }

    public func isToyEnabled(_ toy: DesktopAnimationToyKind) -> Bool {
        enabledToys.contains(toy)
    }

    public func setToy(_ toy: DesktopAnimationToyKind, enabled: Bool) {
        if enabled {
            if !enabledToys.contains(toy) {
                var updated = enabledToys
                updated.insert(toy)
                enabledToys = updated
            }
            if !desktopToysEnabled {
                desktopToysEnabled = true
            } else if !isEnabled {
                isEnabled = true
            }
        } else {
            if enabledToys.contains(toy) {
                var updated = enabledToys
                updated.remove(toy)
                enabledToys = updated
            }
        }
    }

    public func resetToDefaults() {
        isBatchUpdating = true
        isPaused = false
        weatherEnabled = true
        weatherScene = .snow
        intensity = .cozy
        densityScale = 1.0
        speedScale = 1.0
        windStrength = 0.18
        particleSizeScale = 1.0
        accumulateOnWindows = true
        accumulateAtScreenBottom = true
        maxDriftHeight = 28.0
        reactToWindowShake = true
        cursorAnimationEnabled = true
        cursorEffectStyle = .followWeather
        cursorTrailIntensity = 1.0
        brushDriftsWithMouse = true
        stringLightsEnabled = false
        stringLightsPalette = .classicHoliday
        layerMode = .overWindows
        timeOfDayColorTint = true
        showOnAllMonitors = true
        pauseInFullScreen = true
        desktopToysEnabled = false
        enabledToys = []
        desktopToysMonitorDisplayID = 0
        isFormula1Enabled = false
        formula1CarsOnWindows = true
        formula1CarsAtBottom = true
        formula1CarCount = 4
        formula1SpeedScale = 1.0
        formula1ShowSparks = true
        isBatchUpdating = false
        notifyDidChange()
    }

    private func notifyDidChange() {
        guard !isBootstrapping, !isBatchUpdating else { return }
        NotificationCenter.default.post(name: .desktopAnimationsPreferencesDidChange, object: self)
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        if value.isNaN { return lower }
        return Swift.min(Swift.max(value, lower), upper)
    }
}
