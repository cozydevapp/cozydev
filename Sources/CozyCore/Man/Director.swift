import Foundation

// The director decides where the man and his klump go and what they do, and what his face shows. It never moves
// them itself: it only tells the walker and the klump where to go, so every rule of theirs (a pixel a tick for him,
// the klump with his cap and through its top 2 pt a tick, no teleport) holds whatever the signals do. The klump
// lives under his cap, out of sight, and comes out to sit on it only while he conjures in dry weather
// (`klumpIsOut`). What is in
// charge of him, strongest first: the alarm, a running script, the night's small reactions (at rest only), the
// routine entry or track.
//
// What he does of his own accord (`OwnScript`: he waves you welcome, packs, conjures the garden's waiting mushrooms,
// takes his tea break, yawns) is a running
// script too, built from `OwnScripts`' steps and started last, only when he stands calmly in his day (`ownMayStart`).
// The theme's scenes come first: the alarm, a catch, a scheduled event, a compaction and a routine key's script take
// him from it as they take him from a script a routine key started, and so do the storm and his sleep (`endsOwn`),
// which end no script of the theme's. The one that starts otherwise is the packing after a theme's grill, which
// begins on the update the grill is let go, where it left him (`packAfterGrill`).
//
// A beckon is a background tab that waits for the user: he stays on the theme's graph and lives his life, glancing up
// at the tab now and then, and the lantern stays off. The app sets it only when that tab outranks the selected one's
// wait (AlarmChoice), so it never comes with the alarm. The klump stays under his cap. When the beckon ends because you
// went to its tab his face is happy for a moment at once.
//
// His moments play over the pose he stands in, only at rest, in sight, awake and over the poses each is drawn for
// (`ManMoment.basePoses`): the send gesture once for each swarm that leaves for a tab, the greeting when you go to the
// tab that waited, the cap's settle when a run ends, and a breath now and then. They change his frame, never his place
// or his facing, except that he greets you before he runs to the lantern. Only the gesture follows the fireflies into
// the saver modes; the others, his look before he sets off and his glances aside need everyday motion. His gaze moves
// his eyes a pixel toward what he goes to, what moves near him and what he does (`gaze`).
//
// The selected tab's subagents are small klumps (`Brood`): the director gives the brood his cap while he stands or
// sits calmly at rest and in sight in everyday motion (a calm pose, or calm at his tea), his ground and the nearest way out (`wayOut`), and passes on what it
// shows. They are told nothing else and tell him nothing: no small klump holds, delays or changes what he or the
// klump does.

public enum AlarmLight: Equatable, Sendable { case off, asking, done, urgent }

/// One thing an alarm's script let go, on its course: which let-go of its item it is, since when, and the light it keeps.
public struct Aloft: Hashable, Sendable {
    public var number: Int
    public var since: TimeInterval
    public var light: AlarmLight

    public init(number: Int, since: TimeInterval, light: AlarmLight) {
        self.number = number
        self.since = since
        self.light = light
    }
}

public struct DirectorOutput: Equatable, Sendable {
    public var man: ManPlacement
    public var light: AlarmLight
    /// The first 5 minutes of a question.
    public var lightSweeps: Bool
    /// Item ids a running script shows.
    public var shown: Set<String>
    /// The scene time each of `shown` has been shown since: the start of the step that showed it.
    public var shownSince: [String: TimeInterval]
    /// Item ids the running script shows at a step not yet begun, and all a catch waiting its turn shows, less
    /// those shown now: a counted item among them holds back its newest copy, so a new fish is not on the line
    /// before the step that hangs it there.
    public var withheld: Set<String>
    public var hiddenItems: Set<String>
    /// The entry in charge, for checks and stats: "beckon" while a background tab waits, "alarm" while the alarm has
    /// him, and the name of one of cozydev's own ("welcome", "pack", "conjure", "tea", "yawn") while it has him.
    public var routine: String?
    /// The name of the theme's script that has him, on his way to its place too; nil while none has him or one of
    /// cozydev's own does. For the scene's state only: nothing drawn and no revision reads it.
    public var script: String?
    /// The track he rides while a ride step of that script has him on it (`ScriptStep.rides`, the one the script's
    /// number picks); nil off a ride. For the scene's state and for tests only.
    public var ride: String?
    /// Where the klump is and how it is drawn.
    public var klump: KlumpPlacement
    /// What his face shows: the selected tab's agent, a glance up at a background tab that waits, and a happy face
    /// when you go to it.
    public var face: ManFace
    /// Where he was when the step that showed each of `shown` began: the place he stood at, or walked to; what an
    /// item `byMan` stands by.
    public var shownAt: [String: ManSpot] = [:]
    /// How many of the tenths' things stand laid out (`laid:<n>`): in a theme whose tenth's script waits, those he
    /// has set down, one a trip; in any other, the context's tenths.
    public var laid = 0
    /// He looks ahead before setting off in `stand`: he has left his place for an item's `at:`, so what he held
    /// there is put away as he looks. That is the look after a script whose pose went with its props (Lighthouse's reel),
    /// and also the look from a place whose own pose is `stand`. A look in another pose he stood in (at a railing
    /// looking up at the stars, at rest at his rod) still has him there. It is true as well while a step of one of
    /// cozydev's own scripts is in charge and he is at rest, there or elsewhere: what the theme hangs on his place
    /// is put away for his tea, his wave, his yawn and his packing, and comes back after it.
    public var leaving = false
    /// The one of cozydev's own scripts that has him, on his way to it too; `routine` names it then.
    public var own: OwnScript?
    /// The scene time his face's frames count from (`ManSprites.faceFrame`): 0, the scene's own clock, except
    /// through a yawn, whose `zz` is timed to it (`OwnScripts.zzSince`).
    public var faceSince: TimeInterval = 0
    /// The small klumps in sight, one for each subagent on its way out or home, the one whose trip ends first last:
    /// an overlay is its draw's place in the list, so the others keep theirs when it is gone.
    public var smalls: [SmallKlump] = []
    /// What the window shows of the day's garden: the commits that stand, those that come up and the sparks of
    /// his conjuring, on the scene's clock.
    public var garden = GardenShow(up: 0)
    /// The garden is drawn in front of him, its mushrooms before his feet, and no longer under him: while he
    /// stands in its end and conjures. His klump and the small klumps stay over both.
    public var gardenInFront = false

    /// The theme's thing in his hands (`SceneDoc.carried`), laid at his pose's hand point: set only while he is shown
    /// in `hold` or `lead` with it, nil in any other pose.
    public var carried: CarriedDraw?

    /// The theme's thing he set down when the alarm found him carrying it, standing on the ground: set on every update
    /// it stands there, and `carried` is nil on those.
    public var down: SetDown?

    /// The things on their course (`LayerItem.runsItsCourse`): each was read once, as the step that showed it began,
    /// and is in `shown`, `shownSince` and `shownAt` until its end, whether a script still shows it or not. Their
    /// condition is not read again.
    public var onCourse: Set<String> = []

    /// The things an alarm's script let go that are on their course, oldest first, by item: an alarm's round shows
    /// the same thing again while the last one is still up, so several of one item can be in the air at once, each on
    /// its own clock and in its own light. Each such id is also in `shown` and `onCourse`, with the newest's
    /// `shownSince` and `shownAt`. Empty in a theme without an alarm's script.
    public var aloft: [String: [Aloft]] = [:]
    /// For each thing in `shown` an alarm's script shows and that is not aloft, the light it shows: the alarm's light
    /// as the run has it, given only from the run's `lit` step on or while the light stands before him, so what he has
    /// not lit yet is drawn plain. Empty in a theme without an alarm's script.
    public var itemLights: [String: AlarmLight] = [:]
    /// The scene seconds the alarm's script and what it let go would need were the wait over now: the larger of what
    /// is left of the run's end, as it would play from here, and the longest time left of anything aloft; while the
    /// sending's script (`SceneDoc.send`) has him, what is left of it, which may outlast the swarm's own motion. Nil
    /// when that is nothing, and always in a theme with neither script. The view keeps the saver's alarm motion for it
    /// (`AlarmMotion`).
    public var alarmTail: TimeInterval?
    /// The alarm is on, its run's `held` step is pinned (done's, or a question's past `Director.sweep`) and nothing is
    /// aloft: nothing moves until the wait is over, so the saver's alarm motion can rest.
    public var alarmRests = false

    /// The pot is in his hand: he is shown in `pour`'s second or third frame. It follows the frame he is shown in
    /// and never a clock, so a scene that stood still through the pour shows the pot back on the table.
    public var pouring: Bool { !man.hidden && man.pose.holdsThePot(frame: man.frame) }
    /// The mug is in his hand and in sight: he is shown in a pose and frame that has it (`ManPose.showsTheMug`).
    public var mug: Bool { !man.hidden && man.pose.showsTheMug(frame: man.frame) }

    /// Whether he stands at a place: arrived at it, by name, and in sight, and not looking ahead to leave it standing,
    /// his props put away (`leaving`).
    public func stands(at place: String) -> Bool {
        !man.hidden && man.place == place && !leaving
    }

    /// Whether a theme item's condition holds as this output has him: his place, the lantern, his pour and what he has
    /// laid out, as the engine reads an item's condition, and as the director reads a thing's that runs its course.
    public func holds(_ when: StateCondition, world: WorldSnapshot, signals: SceneSignals) -> Bool {
        when.holds(
            world: world, signals: signals, lit: light != .off, pouring: pouring, standsAt: { stands(at: $0) },
            isAt: { man.place == $0 }, laid: laid)
    }
}

/// A thing of the theme's he carries as he is drawn: its name in `SceneDoc.carried`, and how he holds it, which says
/// his pose (`Held.pose`) and the hand points it is laid at (`ManHold.hand`, `ManLead.hand`).
public struct CarriedDraw: Hashable, Sendable {
    public var id: String
    public var held: Held

    public init(id: String, held: Held) {
        self.id = id
        self.held = held
    }
}

/// A thing of the theme's standing on the ground where he set it down: its name in `SceneDoc.carried`, and his left
/// edge, his feet's row and his facing as he stood holding it, in scene pixels of the window as it is now.
public struct SetDown: Hashable, Sendable {
    public var id: String
    public var x: Int
    public var feetRow: Int
    public var facingRight: Bool

    public init(id: String, x: Int, feetRow: Int, facingRight: Bool) {
        self.id = id
        self.x = x
        self.feetRow = feetRow
        self.facingRight = facingRight
    }
}

/// His left edge and the row his feet are on, in scene pixels.
public struct ManSpot: Equatable, Sendable {
    public var x: Int
    public var feetRow: Int

    public init(x: Int, feetRow: Int) {
        self.x = x
        self.feetRow = feetRow
    }
}

extension StateCondition {
    /// Whether every atom holds. An atom this build does not know does not hold. `dark` is nightness over 0.6,
    /// `day` the sun above the horizon, `wet` drizzle, rain or thunder (and snow where the theme lets it fall as rain), `asleep` the man's sleeping hours,
    /// `aurora` over 0.3, `compacting` from the start of a compaction until it ends, `lit` while the lantern is on
    /// (asking, urgent or done, from the moment it is lit until it goes out), which `lit` gives, as the view's
    /// director has it; the wind atoms read the snapshot's faded wind; `at:<place>` asks `standsAt`, false without it;
    /// `by:<place>` asks `isAt` (at the place, out of sight on a hidden step there too), false without it;
    /// `tenths:<n>` the window's context, none read as 0; `laid:<n>` what `laid` says is laid out
    /// (`DirectorOutput.laid`), the context's tenths without it; `pouring` is told by the caller, false without it.
    public func holds(
        world: WorldSnapshot, signals: SceneSignals, lit: Bool, pouring: Bool = false, standsAt: ((String) -> Bool)? = nil,
        isAt: ((String) -> Bool)? = nil, laid: Int? = nil
    ) -> Bool {
        all.allSatisfy { text in
            guard let (atom, negated) = StateCondition.parse(text) else { return false }
            let value: Bool
            switch atom {
            case .windAtLeast(let speed): value = world.wind >= speed
            case .windBelow(let speed): value = world.wind < speed
            case .at(let place): value = standsAt?(place) ?? false
            case .by(let place): value = isAt?(place) ?? false
            case .tenths(let n): value = (signals.contextTenths ?? 0) == n
            case .laid(let n): value = (laid ?? signals.contextTenths ?? 0) == n
            case .flag(let flag):
                switch flag {
                case "day": value = world.arc?.isDay ?? (world.sun.elevation > 0)
                case "dark": value = world.nightness > 0.6
                case "storm": value = world.storm
                case "wet": value = world.wet
                case "asleep": value = world.activity == .sleep
                case "aurora": value = world.aurora > 0.3
                case "fullMoon": value = world.fullMoon
                case "compacting": value = Director.isCompacting(signals)
                case "lit": value = lit
                case "pouring": value = pouring
                default: value = true  // always
                }
            }
            return value != negated
        }
    }
}

public struct Director {
    public static let dwell: TimeInterval = 10
    public static let lightDeadline: TimeInterval = 15
    public static let sweep: TimeInterval = 5 * 60
    /// How long he points at a shooting star, and how long the embers last after a compaction.
    static let pointSeconds: TimeInterval = 1.5
    static let emberSeconds: TimeInterval = 3
    /// How long he glances up at the tab, at the beckon's start and now and then while it lasts. The glances
    /// after the first come about every `glanceEvery`, each moved by up to `glanceJitter` either way.
    static let glanceSeconds: TimeInterval = 1
    static let glanceEvery: TimeInterval = 30
    static let glanceJitter: TimeInterval = 10
    /// How long his face is happy once you have gone to the tab that waited.
    static let happySeconds: TimeInterval = 2
    /// How long he looks toward where he goes before he sets off, standing where he is.
    static let lookAheadSeconds: TimeInterval = 0.3
    /// The set-down of a thing in his arms, in the scene's ticks: held standing, bent to the ground in `light` with
    /// the thing down, and standing again; and of a led thing, let go where it stands, beside it in `stand`. The one
    /// place the look's timing is written; `setDownSeconds` is its cap.
    static let setDownTicks = (hold: 3, bend: 6, rise: 3)
    static let ledTicks = 6
    static let setDownSeconds: TimeInterval = 0.5
    /// How fast, in points a second, he comes down from a lift cut short: about Lighthouse's UFO setting him down, 46 pt in
    /// a little over a second.
    static let descentSpeed: Double = 40
    /// A breath starts this long after the last, moved by up to `breathJitter` either way.
    static let breathEvery: TimeInterval = 4.5
    static let breathJitter: TimeInterval = 0.5
    /// At rest in `stand` he glances aside for `sideGlanceSeconds` about every `sideGlanceEvery`, each moved by up to
    /// `sideGlanceJitter` either way.
    static let sideGlanceSeconds: TimeInterval = 1.5
    static let sideGlanceEvery: TimeInterval = 60
    static let sideGlanceJitter: TimeInterval = 20
    /// At rest fishing his eyes are on the float (`.downAhead`); glance n, from 1, starts about n × `fishGlanceEvery`
    /// in, moved by up to `fishGlanceJitter` either way, and goes out to sea (`.ahead`) for `fishSeaSeconds`.
    static let fishGlanceEvery: TimeInterval = 9
    static let fishGlanceJitter: TimeInterval = 3
    static let fishSeaSeconds: TimeInterval = 2.0
    /// At rest with the garden's nearer end within `gardenNear` points of him, he looks toward it for
    /// `sproutGlanceSeconds` from when a commit's mushroom comes up.
    static let gardenNear = 40
    static let sproutGlanceSeconds: TimeInterval = 1
    /// How long after its key's time a routine key's script may still start, should he come to the key's place late.
    static let keyScriptGrace: TimeInterval = 1.0

    /// A place on the graph, or, as he goes to fetch a set-aside thing, its stop: then `place` is the stop's `from`.
    private struct Aim: Equatable {
        var place: String
        var run: Bool
        var stop: Walker.Stop?

        init(place: String, run: Bool) {
            self.place = place
            self.run = run
        }

        init(stop: Walker.Stop) {
            place = stop.from
            run = false
            self.stop = stop
        }
    }

    private struct Running {
        var name: String
        /// A routine key started it (Lighthouse's cast, bite and reel), or it is one of cozydev's own (`own`): a catch or a
        /// scheduled event cuts in on it.
        var keyed = false
        /// One of cozydev's own, which it is: `keyed` too, so a catch and a scheduled event cut in on it.
        var own: OwnScript?
        /// It never cuts in on a script that has him (`SceneScript.waits`).
        var waits = false
        /// A trip of the tenth's waiting script whose thing is not yet set down (`Director.tripsOwed`).
        var trip = false
        /// A grill begun with the compaction already past its steps (its embers alone, or one long under way): its
        /// steps have gone, so it is let go with the embers even while its last step still waits for him.
        var pastItsSteps = false
        var steps: [ScriptStep]
        /// The scene time step 0 began; moved forward while a step that names a place waits for him there.
        var start: TimeInterval
        /// The scene time it was started at, never moved: one run of a script told from the next.
        var opened: TimeInterval = 0
        /// The script's own number: the slot of the event that started it divided (whole) by the count of scripts
        /// that name that schedule, so each script's runs are counted in its own turns. A ride step that names several
        /// tracks plays `rides[round mod count]`, the same number for every step of the run; 0 for a script no
        /// schedule started, which plays the first.
        var round = 0
        var total: TimeInterval
        /// The last step that has begun with him there, or −1: while a step waits for him, the script shows what the
        /// steps up to it showed, and nothing of steps it started past (a compaction long under way, embers alone).
        var begun = -1
        /// The step that waits for him, pinned, so a pause in the updates longer than it neither skips it nor ends
        /// the script.
        var waitingAt: Int?
        /// Steps played while the scene stood still and he was not at their place: they show and hide nothing (their
        /// items are drawn where he would be), and what they show stays withheld until the script ends.
        var unseen: Set<Int> = []
        /// Where he was as each step began (`DirectorOutput.shownAt`).
        var beganAt: [Int: ManSpot] = [:]
        /// The set-down place of the thing this run carries (`CarriedThing.setDown`), where a step that names
        /// `ScriptStep.carriedPlace` goes: chosen once, as the first step that carries a thing of the theme's has begun.
        var carriedTo: String?
        /// The thing whose set-down place `carriedTo` is: the steps that carry it show this one, so he never holds
        /// one thing on his way to another's place.
        var carriedThing: String?
        /// The choice above is made, or the run carries no thing of the theme's and has none to make.
        var carriedChosen = false
        /// When each step began, on the scene's clock: what a step shows plays from then (`DirectorOutput.shownSince`),
        /// however `start` is moved afterwards by a later step that waits for him.
        var beganTime: [Int: TimeInterval] = [:]

        /// The place each of `beganAt` was taken from, when there was one, so a resize moves it to the new window.
        var beganPlace: [Int: String] = [:]

        /// The wait whose script of the alarm's this run is (`SceneDoc.alarmScript`); nil for every other run. Its
        /// `total` is a round, the seconds before its `back` step, so that step is never in charge by the clock.
        var alarm: SceneSignals.Waiting?
        /// An alarm run whose wait is over, or turned to another, playing its end.
        var ending = false
        /// The way back of an alarm run that ended before its `lit` step had begun: begun at `from`, with each thing
        /// it showed at its age then. Its steps stop where they stood, its `back` step is in charge, and each thing
        /// grows younger until it is gone (`backAge`).
        var back: (from: TimeInterval, ages: [String: TimeInterval])?
        /// The alarm's light as an alarm run had it, the one thing a new round carries over.
        var colour: AlarmLight = .off
        /// The seconds into an alarm run its `held` step is pinned at while the wait no longer loops, so its seconds
        /// do not run however long the updates pause.
        var heldAt: TimeInterval?
        /// The light has stood before him in this run: lit while its first step waited for him, what its steps before
        /// `lit` show stood at the alarm's place, so when he is there he takes it up from its `lit` step as it stood.
        var stood = false
        /// The step marked `send` of a run of the sending's script (`SceneDoc.send`); nil for every other run.
        var sendMark: Int?
        /// The scene time the lead is out on, for a run of the sending's script whose marked step is still to come.
        var sendDue: TimeInterval?
        /// The gesture's chance over the marked step is taken, whether it played or not.
        var sent = false
    }

    /// A set-off held back while he looks toward where he goes, and greets you first when you came to the tab: the
    /// aim the walker gets at `at`, and what he shows standing until then.
    private struct Departure {
        var aim: Aim
        var at: TimeInterval
        var pose: ManPose
        var facingRight: Bool
    }

    /// A routine key that started its script: the track, the key's index in it and the loop it came in.
    private struct KeyTurn: Equatable {
        var track: String
        var index: Int
        var loop: Int
    }

    /// A swarm's cue, by its tab and its start.
    private struct CueKey: Equatable {
        var tab: UUID
        var start: Date
    }

    /// What is wanted of him this update.
    private struct Intent {
        var place: String?
        /// The place of the routine's track key in charge, walk or not: where he goes back to from off the graph
        /// when nothing else names one.
        var keyPlace: String?
        var run = false
        var pose: ManPose?
        /// A frame of `pose` held instead of the clock's.
        var frame: Int?
        var facingRight: Bool?
    }

    private let doc: SceneDoc
    /// The doc's tenth's script (`SceneDoc.tenthScript`), found once: the doc never changes.
    private let tenthScript: String?
    private var graph: PlaceGraph
    private var walker: Walker?
    private var klump: Klump?
    private var aimed: Aim?
    private var aimReached = true
    /// The last place he was sent to, for when he is off the graph and what is in charge names none.
    private var lastPlace: String?
    private var lastT: TimeInterval?
    /// The mug of the tea at a railing is in his hand. It is taken up when the tea shows him in a pose of its own
    /// that has it (the pour from the frame he lifts it in, leaning, sipping) and outlives the tea's script and
    /// whatever cuts it short, so he walks and runs on with it (`carry`, `hurry`). It is let go when the walker
    /// has him out of sight on a door or a hidden edge, at any tick an update caught up; when he is shown in a pose
    /// that cannot have it (a theme's script that takes him where he stands); and on a still update once the tea
    /// is over. While it is held he keeps to walk edges between the tea's spots, a routine that names no place sends
    /// him out first (`placeBack`), and none of cozydev's own starts (`ownMayStart`).
    private var mugInHand = false
    /// The step that carries one of the theme's things, as it began: the run and step it is (`Running.opened`), the
    /// thing chosen then, kept for the step, and whether it is shown yet, latched for the step: from its start, or,
    /// when his way to its place passes a door or a hidden edge, from the first tick he was out of sight in it.
    private var carrying: (script: String, opened: TimeInterval, index: Int, thing: String?, revealed: Bool)?
    /// The theme's thing in his hands at the end of the last update: the thing of the step in charge (`carrying`), once
    /// chosen and shown, while he was drawn with it or the walker had him inside with it; and a set-aside script's while
    /// he stops with it (`aside`). Only the alarm takes him from it: a tenth's or a schedule's script that would cut in
    /// waits until his hands are empty.
    private var inHands: String?
    /// A script of the theme's the alarm found him carrying a thing of in: set aside as it stood, not let go, while he
    /// stops and the thing stands where he stopped (`setAside`).
    private var aside: Aside?
    private struct Aside {
        var run: Running
        /// The step that carried, which the run takes up again from its start.
        var index: Int
        var thing: String
        /// Where he set it down, on the graph as it is: nil until he stood at rest in sight.
        var stop: Walker.Stop?
        /// His facing as he stood holding it.
        var facingRight: Bool
        var phase: Phase

        enum Phase: Equatable {
            /// Halted, finishing a leg out of sight, a door's or a hidden edge's, with the thing in his hands.
            case stopping
            case settingDown(since: TimeInterval)
            /// On the ground at `stop`.
            case down
            /// He takes it up at `stop`, turning first when he came back to it facing the other way (`turns`).
            case pickingUp(since: TimeInterval, turns: Bool)
        }
    }
    // The routine.
    private var current: Int?
    private var currentSince: TimeInterval = 0
    private var trackLeads: [String: [Double]] = [:]
    // The alarm.
    private var alarmStart: TimeInterval?
    private var lit = false
    // Scripts and what has already started them.
    private var running: Running?
    /// A script let go before its time was out (`letGo`) that showed or hid an item marked `playsOut`: those items go
    /// on being shown and hidden on its clock, without him, until its time is out. One at a time; a new one replaces it.
    private var playingOut: Running?
    /// The things marked `runsItsCourse`, each with its course's length (`SceneDoc.courseLength`).
    private let courses: [String: (length: TimeInterval, when: StateCondition?)]
    /// The things on their course: since when, from the step that showed them, and where he was as it began.
    private var onCourse: [String: (since: TimeInterval, at: ManSpot?)] = [:]
    /// For each thing that runs its course, the start of the showing last judged: a showing is judged once, as its
    /// step begins, and one that comes while its course runs is used up without being shown.
    private var judged: [String: TimeInterval] = [:]
    /// The things that run their course among those the alarm's scripts show, found once: none in a theme without
    /// one, so nothing below costs it anything. An alarm's round shows the same thing again every round
    /// while the last one is still up, so each showing starts a course of its own (`aloft`) instead of being used up.
    private let alarmCourses: Set<String>
    /// The courses of `alarmCourses` under way, oldest first: which let-go of its item each is, since when, where he
    /// was as its step began, and the light it had in his hands.
    private var aloft: [String: [(number: Int, since: TimeInterval, at: ManSpot?, light: AlarmLight)]] = [:]
    /// How many times each of `alarmCourses` has been let go, for as long as the director lives, so a drawing can
    /// tell one let-go from the next (each drifts its own way).
    private var letGos: [String: Int] = [:]
    /// The items marked `playsOut`.
    private let playsOut: Set<String>
    private var seenTenth: Date?
    private var seenEvents: Set<String> = []
    private var pointUntil: TimeInterval?
    private var lastStar: Int?
    /// The last routine key that started its script, so each key does so once a loop.
    private var keyTurn: KeyTurn?
    /// A catch the alarm ended, or that came while it had him: at most one, the latest.
    private var pendingCatch = false
    /// A schedule's waiting script whose event began while a script of the theme's or a routine key's had him: the
    /// latest only, with its event's key in `seenEvents` and when it began, so it starts where the event's clock
    /// stands once he is free, if the event is still on.
    private var pendingEvent: (name: String, event: String, eventStart: TimeInterval, round: Int)?
    /// At the end of the last update he stood at rest at his routine place.
    private var settled = false
    /// At the end of the last update a script or the alarm had him: on the update that lets him go, an owed trip
    /// starts from where he stands rather than after he has gone back to his routine place.
    private var held = false
    /// The tenth's script waits (`SceneScript.waits`): each new tenth is a trip owed, played in full when he is free,
    /// and what it shows is laid out one thing a trip (`laid`).
    private let tenthWaits: Bool
    /// How many of the tenths' things stand laid out (`DirectorOutput.laid`).
    private var laid = 0
    /// The trips owed by a waiting tenth's script, the one under way until it sets its thing down; never more than
    /// the context's tenths not yet laid out.
    private var tripsOwed = 0
    /// The context's tenths at the last update, nil before the first: a rise is laid out at once unless a fresh
    /// tenth owes a trip for it.
    private var lastContext: Int?
    /// A compaction began while a script of the theme's had him: the grill starts from its first step once he is
    /// free, whether or not the compaction and its embers are still on.
    private var grillOwed = false
    /// The tea break last begun: the work it belongs to, by its start, and its slot in that work, so each slot is
    /// taken at most once, however it ended.
    private var teaTaken: (since: Date, slot: Int)?
    /// The welcome and the yawn he was last asked for, by their moments (`SceneSignals.welcomeAt`, `yawnAt`), once
    /// each has been played or dropped: the signals keep the moment, and each is answered once.
    private var seenWelcome: Date?
    private var seenYawn: Date?
    /// The yawn of a late night last begun or lost, by its number (`OwnScripts.yawnStart`), so that one is not
    /// yawned twice in the ten seconds it may start in.
    private var yawnTaken: Int?
    /// The theme has no scene of its own for a compaction (`SceneDoc.namesCompacting`): he packs through one.
    private let packsThrough: Bool
    // The garden and his conjuring.
    /// This window's count of the day's garden: what stands, what rises and what waits for him.
    private var tally = GardenTally()
    /// Where he conjures and whether the garden lies to his right there: the theme's `conjure` spot, when his
    /// graph holds it and the theme has a garden. Nil in a theme that cannot conjure.
    private var conjureSpot: (place: String, facingRight: Bool)?
    /// His gesture, while the conjuring has him and he stands at its place with its first step no longer waiting
    /// for him, through his look afterwards: the scene time it began, and whether the waiting have begun to rise
    /// at it. Nil on his way there and at every other time.
    private var gesture: (from: TimeInterval, rose: Bool)?
    /// The remote's `conjure` last answered, by its moment (`SceneSignals.conjureAskedAt`).
    private var seenConjureAsk: Date?
    /// The commit's moment (`SceneSignals.commitAt`) the tally last had commits waiting or rising at: that
    /// commit came up through the tally, and never as a sprout of the moment alone (`momentsSprout`).
    private var talliedMoment: Date?
    /// The scene time the garden's last rising began, for his glance at it.
    private var roseAt: TimeInterval?
    // His face.
    private var faces: FaceChooser
    /// What moves the glances; two directors with the same seed glance together.
    private let seed: UInt64
    /// The scene time the beckon in charge was first seen, and its own start, so another tab's is seen as new.
    private var beckonStart: TimeInterval?
    private var beckonSince: Date?
    /// Until when his face is happy, once a beckon ended because you went to its tab.
    private var happyUntil: TimeInterval?
    // His moments and his gaze.
    private var player = MomentPlayer()
    /// The swarm last seen, so each one starts the gesture once.
    private var seenCue: CueKey?
    /// The scene time of the gesture's one chance for the swarm last seen, while it is still to come: the update it
    /// was first seen on plus the lead.
    private var gestureDue: TimeInterval?
    /// The end of a run the walker last reported.
    private var seenRunEnd: Int?
    /// When his next breath is due while he stands at rest in everyday motion, and how many he has taken.
    private var nextBreath: TimeInterval?
    private var breaths = 0
    /// Since when he has stood at rest in `stand` in everyday motion, for his glances aside.
    private var standSince: TimeInterval?
    /// Since when he has been at rest in `fish` in everyday motion with no script running, for his glances off the
    /// float; it starts over after every script.
    private var fishSince: TimeInterval?
    private var departure: Departure?
    /// What the last update showed of him. Its x and feet row are pixels of the window as it was then: after a resize
    /// they are no longer his spot, and nothing reads them.
    private var lastMan: ManPlacement?
    /// The pose, frame and facing he was drawn in on the update before the passage he is on began (what its steps
    /// before any that names a pose show him in), and the tick of the scene its first tick fell on, so what its steps
    /// show keeps its time while a still scene holds him on one of its ticks. Nil off a passage.
    private var passageRest: (pose: ManPose, frame: Int, facingRight: Bool, first: Double)?
    /// The script whose step was in charge of him at the last update, if one was: a look before setting off holds his
    /// pose only while what gave it is still in charge, and stands him otherwise, never a surf without its board or a
    /// grill without its tongs.
    private var lastScript: String?
    /// The script whose lift step had him in the air at the last update, if one did.
    private var lastLifter: String?
    /// A lift cut short, its script no longer in charge while he is up (the alarm or the grill took its place, or it
    /// ended in the air): the height he was at, when, and which way he faced. He comes down from it at `descentSpeed`,
    /// standing, held where he is and not at rest, instead of dropping to the ground in one frame.
    private var descent: Descent?
    struct Descent {
        var from: Int
        var at: TimeInterval
        var facingRight: Bool
    }
    /// The ride step that drew him at the last update: its script and step, its track and the time on it he was drawn
    /// at. Once the step in charge is no longer that ride, whatever took its place (the next step, the alarm, the
    /// grill, the script's end), he is set down on the graph where the ride left him. Nil when the last update drew
    /// him where the walker had him, though a ride step was in charge (it waited for him, or its track's places are
    /// not on the graph): there is nowhere else to set him down.
    private var riding: (script: String, index: Int, track: Track, clock: TimeInterval)?
    /// The doc's tracks with their keys in time order, sorted once for the routine's tracks and the rides.
    private let sortedTracks: [String: Track]
    /// The selected tab's subagents as small klumps.
    private(set) var brood = Brood()
    /// His spot at each end of a door or a hidden edge of the graph as it is now: the ways out for the small klumps.
    private var doorEnds: [(x: Int, y: Int)]

    /// The poses a night reaction may interrupt. He does not leave bracing, surfing, anything of a gust, his cast or
    /// his strike, sleeping, lying or anything else he is busy with.
    static let calm: Set<ManPose> = [.stand, .look, .gaze, .fish]
    /// The poses a passage keeps from before it began until a step names one: those he rests in. Any other (a walk's
    /// frame, a pose drawn with a thing in his hands or a script's prop) shows him standing instead.
    static let passageKeeps: Set<ManPose> = [.stand, .look, .gaze, .sit, .lie, .sleep]
    /// His calm poses at his tea, where the small klumps may come and go from his cap: sitting, and leaning with the
    /// mug or sipping from it at a railing.
    static let atTea: Set<ManPose> = [.sit, .cup, .sip]

    /// `seed` moves his blinks and his glances.
    public init(doc: SceneDoc, graph: PlaceGraph, seed: UInt64 = 0) {
        self.doc = doc
        tenthScript = doc.tenthScript
        tenthWaits = doc.tenthScript.flatMap { doc.scripts[$0]?.waits } ?? false
        playsOut = Set(doc.layers.flatMap(\.items).filter(\.playsOut).map(\.id))
        var courses: [String: (length: TimeInterval, when: StateCondition?)] = [:]
        for item in doc.layers.flatMap(\.items) where item.runsItsCourse {
            if let length = doc.courseLength(of: item) { courses[item.id] = (length, item.when) }
        }
        self.courses = courses
        let alarmShows = Set(doc.alarmScripts.flatMap { doc.scripts[$0]?.steps.flatMap(\.show) ?? [] })
        alarmCourses = alarmShows.filter { courses[$0] != nil }
        sortedTracks = doc.tracks.mapValues {
            Track(loop: $0.loop, keys: $0.keys.sorted { $0.t < $1.t }, rigid: $0.rigid)
        }
        self.graph = graph
        self.seed = seed
        faces = FaceChooser(seed: seed)
        packsThrough = !doc.namesCompacting
        doorEnds = Self.doorEnds(of: graph)
        conjureSpot = conjuringSpot()
    }

    /// The layer changed size. The walker keeps his spot relative to the place he stands at or walks toward, and the
    /// klump moves as he did, under his cap or on it; the next update
    /// re-aims them. The small klumps on their way move as he did too, their ways out with them.
    public mutating func resize(_ graph: PlaceGraph) {
        self.graph = graph
        let before = walker?.spot
        walker?.resize(graph)
        let after = walker?.spot
        let moved = before.flatMap { b in after.map { (x: Double($0.x - b.x), y: Double($0.y - b.y)) } } ?? (0, 0)
        klump?.resize(layerWidth: graph.width, manMoved: moved)
        brood.resize(moved: moved)
        doorEnds = Self.doorEnds(of: graph)
        conjureSpot = conjuringSpot()
        aimed = nil
        trackLeads = [:]
        // What stands by him moves with him: each begun step's spot from its place in the new window. What plays out
        // moves as it would had its script run on.
        Self.placeBegun(&running, on: graph)
        Self.placeBegun(&playingOut, on: graph)
        // What a set-aside run showed stands by where he was too; the thing itself is placed from its stop each update.
        if aside != nil {
            var run: Running? = aside?.run
            Self.placeBegun(&run, on: graph)
            if let run { aside?.run = run }
        }
    }

    /// Each begun step's spot from its place on `graph`.
    private static func placeBegun(_ script: inout Running?, on graph: PlaceGraph) {
        guard var r = script else { return }
        for (i, place) in r.beganPlace {
            if let point = graph.point(place) { r.beganAt[i] = ManSpot(x: point.x, feetRow: point.y) }
        }
        script = r
    }

    static func isCompacting(_ signals: SceneSignals) -> Bool {
        guard let since = signals.compactingSince else { return false }
        if let done = signals.compactedAt, done >= since { return false }
        return true
    }

    // MARK: Update

    /// How far behind the last update's time one may be and still be on the same clock. A still frame is timed at
    /// the moment it is drawn and a moving one at the display's next frame, so the first still frame after a moving
    /// one is behind it by less than a frame of the display; a scene clock that started over is behind by far more.
    static let clockSlack: TimeInterval = 0.1

    /// With `still`, the scene stands still: he stays where he stood (the walker gets no ticks) while the
    /// alarm, the lantern's deadline, the routine and the scripts keep their own clocks, so when the scene
    /// moves again he walks on from where he stood toward whatever is wanted of him then. The klump, since nothing
    /// is seen to move, is at once where it is wanted, under his cap or seated on it, never half sunk.
    ///
    /// `everyday` is the scene in everyday motion: moving, and Reduce Motion off. Without it he neither greets,
    /// settles his cap, breathes, looks ahead nor glances aside, and sets off at once.
    ///
    /// `everydayCanReturn` says that everyday motion can be counted on to come back (`SceneFrame.everydayCanReturn`:
    /// the scene has it, or the window not being in front is all that keeps it from it): only then does a commit
    /// wait for him to conjure it.
    public mutating func update(
        world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval, still: Bool = false, everyday: Bool = false,
        everydayCanReturn: Bool = false
    ) -> DirectorOutput {
        // A time that is not finite, or absurd, stands for the last one (the walker clamps the same way).
        let t = t.isFinite ? min(max(t, 0), 1e12) : (lastT ?? 0)
        let date = world.date
        let wentBack = lastT.map { t < $0 - Self.clockSlack } ?? false
        // Behind the last update at all, a still frame's slack too: what runs its course is judged again from here.
        let behind = lastT.map { t < $0 } ?? false
        lastT = t
        let everyday = everyday && !still
        let conjuring = running?.own == .conjure

        // A tab beckons: the lantern stays out.
        let beckon = signals.beckon
        // The alarm.
        let alarmActive = beckon == nil && signals.waiting != .none
        if alarmActive {
            if alarmStart == nil { alarmStart = t }
        } else {
            alarmStart = nil
            lit = false
        }
        // Seconds since the alarm began, and since the question when one is asked. A `done` restarts
        // `waitingSince`, so the lantern's 15 s run from the first signal, never from the latest.
        let sinceAlarm = alarmStart.map { t - $0 } ?? 0
        let asked =
            signals.waiting == .asking ? (signals.waitingSince.map { date.timeIntervalSince($0) } ?? sinceAlarm) : 0
        let deadlineElapsed = max(sinceAlarm, asked)

        selectRoutine(world: world, signals: signals, at: t)
        seeGarden(signals: signals, date: date, wentBack: wentBack, everyday: everyday, at: t)
        // In the air on a ride nothing takes him from its script, so he is never seen to drop out of the air: the
        // alarm, and whatever else would let the script go or start another, acts on the update after the one he
        // lands on, at most `Caps.airSeconds` and a tick on. A still scene, where nothing is seen to move, waits for nothing.
        let flying = !still && inTheAir(at: t)
        if !flying {
            updateScripts(
                world: world, signals: signals, at: t, alarmActive: alarmActive, asked: asked, still: still,
                everyday: everyday, canReturn: everydayCanReturn, wentBack: wentBack)
        }
        chooseCarriedPlace(world: world, signals: signals, at: t)
        // A ride that is over, run its course or cut short by whatever took its place, sets him down on the graph
        // where it left him before anything aims him, so he walks on from there and never springs back to its start.
        if let was = riding, !(running.map { $0.name == was.script && Self.state(of: $0, at: t).index == was.index } ?? false) {
            landRide(was.track, at: was.clock)
            riding = nil
        }
        // You went to the tab that waited: he greets you, before the lantern has him.
        let greeted = noteBeckon(beckon, signals: signals, at: t)

        // Who is in charge.
        var intent: Intent
        var scripted = false
        // The thing he set down has him once the alarm and its script are over: he fetches it and takes it up, before
        // his routine has him, whatever the hour or the weather.
        let fetching = aside != nil && running == nil && !alarmActive
        // The alarm sends him to its place in its pose only in a theme with no script for the wait: a script of the
        // alarm's is a script like any other, so a step at a place and what he carries wait for him as they always do,
        // and only his run to it is the alarm's.
        if alarmActive, running?.alarm == nil, !flying {
            intent = Intent(place: doc.alarm.place, run: true, pose: doc.alarm.pose)
        } else if let r = running {
            scripted = true
            intent = scriptIntent(of: r, at: t)
        } else if fetching {
            intent = Intent()
        } else {
            intent = routineIntent(at: t)
        }
        let routinePose = intent.pose
        let routineWanted = !alarmActive && !scripted && !fetching

        // Tell the walker.
        if walker == nil {
            // Where he is wanted, or, under a script whose step names no place (launched mid-visit), where his routine
            // has him, so what comes to him finds him there.
            let start = intent.place ?? routineIntent(at: t).place ?? startPlace
            walker = Walker(graph: graph, at: start)
        }
        // Only a still scene, where nothing moves, shows him at once at the place in charge when he is off the graph.
        // In everyday motion he looks toward a new place for a moment before he sets off from rest, and greets you
        // first when you came to the tab.
        // With the mug in his hand and a routine that names no place, he is not settled where he stands, at the
        // railing, in a pose that cannot have it: he is sent where he would be sent back to from off the graph, but
        // never to the last place he was sent to, which is where the tea left him, so he goes out by its door.
        let mugOut = mugInHand && routineWanted && intent.place == nil
        // Stopping with a set-aside script's thing in his hands, he is given no aim, whoever is in charge, until he
        // stands at rest in sight; nor while he sets it down, until its ticks are over, or at once in a still scene.
        // Then what is in charge sends him off with no look ahead: the set-down stood in its place. Nor while he takes
        // it up again. Fetching it, he is aimed at its stop until he stands there.
        var setDownOver = false
        if let a = aside, let n = setDownTick(at: t), still || n >= setDownLength(a) {
            aside?.phase = .down
            setDownOver = true
        }
        let stopping = aside?.phase == .stopping
        let unaimed = stopping || setDownTick(at: t) != nil || pickUpTick(at: t) != nil
        if unaimed {
            departure = nil
        } else if let aim = fetching
            ? aside.flatMap(fetchAim)
            : (intent.place ?? (walker!.offGraph || mugOut ? placeBack(at: t, skippingLast: mugOut) : nil))
                .map({ Aim(place: $0, run: intent.run) })
        {
            let place = aim.place
            if still, walker!.offGraph {
                aimReached = walker!.jump(to: place)
                aimed = aim
                departure = nil
            } else if aimed != aim {
                if departure?.aim != aim {
                    departure =
                        setDownOver ? nil : departing(to: aim, greeted: greeted, everyday: everyday, world: world, at: t)
                }
                if let d = departure, t < d.at {
                    // He stands where he is, looking toward it.
                } else {
                    departure = nil
                    // To the tea's spots with the mug he keeps to walk edges, never through a door or a hidden one.
                    aimReached = aim.stop.map { walker!.go(to: $0, run: aim.run) }
                        ?? walker!.go(to: place, run: intent.run, walkOnly: mugInHand && running?.own == .tea)
                    aimed = aim
                    // Sent out with the mug to a place he cannot reach, he would stand at the railing with it for
                    // good and nothing of his own would start; he lets it go there instead.
                    if mugOut, !aimReached { mugInHand = false }
                }
            } else {
                departure = nil
            }
            if aim.stop == nil { lastPlace = place }
        } else {
            departure = nil
        }
        // A lift cut short brings him down where he is (`descent`); the script that lifted him, while it is in
        // charge, has him from where its lift left him (Lighthouse's UFO takes him up on a hidden step). A still scene shows
        // him on the ground at once.
        if still {
            descent = nil
        } else if descent == nil, let lifter = lastLifter, running?.name != lifter, let last = lastMan, last.lift > 0 {
            descent = Descent(from: last.lift, at: t, facingRight: last.facingRight)
        }
        if let d = descent, d.height(at: t) == 0 { descent = nil }
        // A hidden or a lift step holds the walker while it is in charge and he is at rest, so he cannot walk unseen
        // nor walk off from under where he is lifted; a descent holds it until he lands.
        let hiding = scripted && walker!.arrived && running.map { Self.holdsHim(Self.state(of: $0, at: t).step) } == true
            || descent != nil
        // A way in waits until the klump is wholly under his cap, where it is but for the ticks it is out at his
        // conjuring and the 8 it takes to glide down after: it is seen on no way, whether or not he has a look
        // round to stand through first.
        walker!.holdsBeforeWay = !(klump?.underHisCap == true)
        var man = still || hiding ? walker!.hold(to: t) : walker!.step(to: t)
        // Coming down he is not at rest: no pose, night reaction, lantern, step or catch takes him in the air.
        let atRest = walker!.arrived && !man.hidden && descent == nil
        // Coming out of a door he sets it down on the first tick he stands still in sight, though the leg's last
        // ticks, the door shutting behind him, are not over.
        if stopping, !man.hidden, descent == nil, let stop = atRest ? walker!.stop : walker!.standingOut {
            standItDown(on: stop, facingRight: man.facingRight, at: t, still: still)
        }
        if fetching, atRest, let a = aside, a.phase == .down, atTheStop(a) {
            beginPickUp(facingRight: man.facingRight, at: t)
        }
        // Unaimed while he stops, sets the thing down or takes it up, he is at no place of what is in charge, and takes
        // none of its poses; nor does a moment play over him, which needs him placed.
        let placed = !unaimed && pickUpTick(at: t) == nil && (intent.place == nil || aimReached)
        let waiting = holdStepForHim(man, atRest: atRest, at: t, still: still)
        // His gesture begins on the update the conjuring's first step no longer waits for him, standing at its
        // place with something to conjure. With nothing left to conjure there, or anywhere but at its place (one he
        // cannot get to is not waited for), the conjuring is over before he is shown in it: he stands where he is
        // for this update, and the routine has him from the next.
        if running?.own == .conjure, !waiting {
            let there = atRest && conjureSpot != nil && man.place == conjureSpot?.place
            if gesture == nil, there, tally.waiting > 0 {
                gesture = (t, false)
            } else if gesture == nil || !there {
                letGo(at: t)
                scripted = false
                intent = Intent()
            }
        }
        if running?.own != .conjure { gesture = nil }
        // He takes up the light that stood before him: on the update its first step no longer waits for him the run
        // goes on from its `lit` step, as the light stood, with the steps before it begun at their offsets, so what
        // they showed keeps the clock it stood at and he never readies a lantern already lit. A run that did not stand
        // begins at its first step.
        if !waiting, var r = running, r.stood, r.begun < 0, !r.ending, let lit = doc.scripts[r.name]?.alarmMarks?.lit {
            Self.pin(&r, to: lit, at: t)
            running = r
            intent = scriptIntent(of: r, at: t)
        }
        tendGarden(cut: conjuring, date: date, at: t, everyday: everyday, canReturn: everydayCanReturn)
        // Before his gaze is asked, which looks at what begins to rise.
        let garden = gardenShown(signals: signals, date: date, at: t)
        // On a ride that has begun his feet follow its track from its first key, the walker held at that key's place
        // under him; between keys he stands at no place. He is drawn as the last key he has reached that names a
        // drawing has him: its pose, at its frame or the clock's, or the step's pose at a key's bare frame; before
        // any such key, as the step has him.
        var ridden: String?
        if let ride = riding(at: t, waiting: waiting), let spot = rideSpot(ride.track, at: ride.clock) {
            ridden = ride.name
            man.x = spot.x
            man.feetRow = spot.y
            // In the air he is drawn raised by the track's height over the ground under him.
            man.lift = spot.lift
            man.place = nil
            man.between = Self.between(ride.track, at: ride.clock)
            riding = (running!.name, ride.index, ride.track, ride.clock)
            let drawing = ride.track.drawing(at: ride.clock)
            if let pose = drawing.pose {
                intent.pose = pose
                intent.frame = drawing.frame
            } else if let frame = drawing.frame {
                intent.frame = frame
            }
        } else {
            riding = nil
        }

        // The night's small reactions, for a man at rest outdoors.
        noteShootingStars(world: world, at: t)
        if routineWanted, atRest, world.nightness > 0.6, Self.calm.contains(routinePose ?? .stand) {
            if let until = pointUntil, t < until {
                intent.pose = .point
                intent.frame = nil
            } else if world.iss != nil {
                intent.pose = .wave
                intent.frame = nil
            }
        }

        // The mug of the tea at a railing (`mugInHand`) is let go when the walker had him out of sight at any tick of
        // this update, and on a still update once the tea is over.
        if mugInHand, man.wasInside || still && running?.own != .tea { mugInHand = false }
        let carrying = mugInHand
        if let d = descent {
            man.show(.stand, facingRight: d.facingRight, at: t)
        } else if let d = departure {
            // His look before he sets off with the mug is `carry`'s first frame, unless he leans with it.
            if carrying, d.pose != .cup {
                man.show(.carry, facingRight: d.facingRight, at: t, frame: 0)
            } else {
                man.show(d.pose, facingRight: d.facingRight, at: t)
            }
        } else if atRest && placed {
            if let pose = intent.pose { man.show(pose, facingRight: nil, at: t, frame: intent.frame) }
            if let facing = intent.facingRight { man.facingRight = facing }
        }
        // On a script edge he is drawn as the step of its script in charge has him (`passageView`). A new passage, or
        // the next of two that follow each other, starts from the pose and frame he was last drawn in.
        if let p = man.passage {
            let began = lastMan?.passage.map { $0.script != p.script || $0.tick > p.tick } ?? true
            if let last = lastMan, passageRest == nil || began {
                let now = (min(max(t * Walker.ticksPerSecond + 1e-9, 0), 1e15)).rounded(.down)
                passageRest = (last.pose, last.frame, last.facingRight, now - Double(max(p.tick, 1) - 1))
            }
        } else {
            passageRest = nil
        }
        let passage = passageView(of: man, at: t)
        if let v = passage {
            man.show(v.pose, facingRight: v.facingRight, at: t, frame: v.frame)
            // The walker leaves the passage facing as it drew him, so the tick after it neither flips him nor turns
            // him from the other side.
            walker?.face(right: man.facingRight)
        }
        // With the mug, his walk is `carry` and his run `hurry` on the walker's frame, on a way's keys too; his turn
        // is `carry`'s first frame; and where he stands for a tick between two edges he keeps the pose and frame he
        // carried or ran in, `carry`'s first if neither.
        if carrying, departure == nil, descent == nil, man.passage == nil, ManPose.carriesTheMug.contains(man.pose) {
            let held = lastMan.flatMap { $0.pose == .carry || $0.pose == .hurry ? $0 : nil }
            switch man.pose {
            case .walk: man.show(.carry, facingRight: nil, at: t, frame: man.frame)
            case .run: man.show(.hurry, facingRight: nil, at: t, frame: man.frame)
            case .turn: man.show(.carry, facingRight: nil, at: t, frame: 0)
            default: man.show(held?.pose ?? .carry, facingRight: nil, at: t, frame: held?.frame ?? 0)
            }
        }
        // The tea takes the mug up when it shows him in a pose of its own that has it; a pose that cannot have it
        // lets it go.
        if scripted, running?.own == .tea, !man.hidden, man.pose.isTheTeasOwnWithTheMug(frame: man.frame) {
            mugInHand = true
        } else if mugInHand, !man.pose.showsTheMug(frame: man.frame) {
            mugInHand = false
        }
        let skis = scripted ? running.flatMap { Self.state(of: $0, at: t).step?.carry } : nil
        showSkis(&man, carried: skis, at: t, atRest: atRest, ownPose: atRest && placed && intent.pose != nil)
        let carried = showCarried(
            &man, scripted: scripted, world: world, signals: signals, run: intent.run, at: t, atRest: atRest,
            ownPose: atRest && placed && intent.pose != nil)
        // Turned to it, he faces as he held it, so the walker sets off from there.
        if let a = aside, let n = pickUpTick(at: t), n >= pickUp(a).turn { walker?.face(right: a.facingRight) }

        // The lantern.
        if alarmActive, !lit {
            if let r = running, r.alarm != nil {
                // An alarm's script lights it from the update its step marked `lit` begins, not on his arrival: what
                // he does before it (readying the lantern) is in the dark. The step in charge begins on this update
                // unless it waits for him (below, where `begun` is moved).
                let reached = waiting ? r.begun : Self.state(of: r, at: t).index
                if !r.ending, let marks = doc.scripts[r.name]?.alarmMarks, reached >= marks.lit { lit = true }
            } else if atRest && placed && aimed?.place == doc.alarm.place {
                lit = true
            }
            if deadlineElapsed >= Self.lightDeadline { lit = true }
            // A still scene, where he cannot walk to it, lights an alarm's script at once: the light stands at its
            // place without him (below), as it will when he is there.
            if still, running?.alarm != nil { lit = true }
        }
        var light = AlarmLight.off
        if alarmActive && lit {
            light = signals.waiting == .done ? .done : (signals.isUrgent(at: date) ? .urgent : .asking)
        }
        // What an alarm's script has in his hands shows the light as it is now, so a still frame says urgent at once;
        // a run that is ending keeps the light its end began in.
        // Asked of `running` in place, so a theme without an alarm's script copies no run here.
        if light != .off, running?.alarm != nil, running?.ending == false, running?.colour != light {
            running?.colour = light
        }
        let sweeps = light != .off && signals.waiting == .asking && asked < Self.sweep

        // A hidden step that has begun has him out of sight where he stands; the walker keeps him there.
        // Only at rest: a scene that went still while he walked does not hide him where he froze.
        if scripted, !waiting, walker!.arrived, let r = running, Self.state(of: r, at: t).step?.hidden == true {
            man.hidden = true
        }
        // A lift step that has begun raises his feet over where he stands, eased over its seconds; the walker keeps
        // him at his place, and he is not at rest on the ground for its seconds.
        var lifted = false
        if scripted, !waiting, walker!.arrived, let r = running {
            let s = Self.state(of: r, at: t)
            if let lift = s.step?.lift, let step = s.step {
                // The way back's step runs from the end's start, not from where the stopped clock would put it.
                let into = r.back.map { t - $0.from } ?? (t - r.start - Self.offset(of: s.index, in: r))
                man.lift = lift.points(at: into, of: step.seconds)
                lifted = true
            }
        }
        lastLifter = lifted ? running?.name : nil
        if !lifted, let d = descent {
            man.lift = d.height(at: t)
            lifted = true
        }

        settled = routineWanted && atRest && placed && departure == nil
        held = running != nil || alarmActive || aside != nil
        updateMoments(
            &man, still: still, everyday: everyday, greeted: greeted,
            atRest: atRest && !lifted && (placed || departure != nil), world: world, signals: signals, at: t)
        let klumpPlacement = updateKlump(man: man, world: world, at: t, still: still)
        // The small klumps come out of his cap and home to it only while he stands or sits calmly at rest on the
        // ground, in sight, in everyday motion: in a calm pose or calm at his tea. In any other pose (paddling
        // on the water in a theme's script, grilling, waving, yawning, packing, at the lantern, asleep), riding,
        // lifted or coming down he has no cap for them.
        let sends = everyday && atRest && !man.hidden && !lifted && riding == nil
            && (Self.calm.contains(man.pose) || Self.atTea.contains(man.pose))
        let smalls = brood.update(
            agents: signals.agents, tab: signals.selected, cap: sends ? Self.capTop(of: man) : nil,
            ground: Double(man.feetRow), exit: wayOut(from: man), at: t, still: still)
        man.gaze = gaze(man: man, atRest: atRest && !lifted, still: still, everyday: everyday, at: t)
        lastMan = man
        lastScript = scripted ? running?.name : nil
        let face = updateFace(man: man, signals: signals, at: t, still: still)
        var shown = Set<String>(), hidden = Set<String>()
        var since: [String: TimeInterval] = [:]
        var shownAt: [String: ManSpot] = [:]
        // The things an alarm's run shows in its light (`DirectorOutput.itemLights`), and that light.
        var inLight: (ids: Set<String>, light: AlarmLight)?
        if var r = running {
            let s = Self.state(of: r, at: t)
            // On the way back no step begins: what the steps that had begun showed plays backward (below).
            if !waiting, r.back == nil {
                // Where he is as each step begins: the place he stands at, or the one he walks to.
                let place = (man.place ?? aimed?.place).flatMap { graph.point($0) != nil ? $0 : nil }
                let spot = place.flatMap { graph.point($0) }.map { ManSpot(x: $0.x, feetRow: $0.y) }
                    ?? ManSpot(x: man.x, feetRow: man.feetRow)
                if s.index > r.begun {
                    for i in (r.begun + 1)...s.index {
                        r.beganAt[i] = spot
                        r.beganPlace[i] = place
                        // When it began, on the script's clock as it stands now: steps passed over in one update
                        // began at their offsets from the step in charge; the one in charge at its own.
                        r.beganTime[i] = r.start + Self.offset(of: i, in: r)
                    }
                }
                r.begun = s.index
                // A trip sets its thing down as its first step that shows anything begins.
                if r.trip, r.begun >= (r.steps.firstIndex { !$0.show.isEmpty } ?? 0) {
                    r.trip = false
                    // Never over the context, and never down to it while the grill holds what is laid.
                    laid = max(laid, min(laid + 1, signals.contextTenths ?? 0))
                    tripsOwed = max(0, tripsOwed - 1)
                }
                running = r
            }
            (shown, hidden, since, shownAt) = Self.played(r, through: r.begun)
            // The light before him: lit while its first step still waits for him, what the steps before `lit` show
            // stands at the alarm's place, each thing as old as it would be at the `lit` step's start, which is where
            // he takes it up when he is there.
            if light != .off, r.alarm != nil, r.begun < 0, !r.ending, let lit = doc.scripts[r.name]?.alarmMarks?.lit {
                var before = r
                Self.pin(&before, to: lit, at: t)
                let spot = graph.point(doc.alarm.place).map { ManSpot(x: $0.x, feetRow: $0.y) }
                    ?? ManSpot(x: man.x, feetRow: man.feetRow)
                for i in 0..<lit { before.beganAt[i] = spot }
                (shown, hidden, since, shownAt) = Self.played(before, through: lit - 1)
                if !r.stood {
                    r.stood = true
                    running = r
                }
                inLight = (shown, r.colour)
            } else if r.alarm != nil, let lit = doc.scripts[r.name]?.alarmMarks?.lit, r.begun >= lit {
                // From the step that lights it on; what he readies before it is drawn plain.
                inLight = (shown, r.colour)
            }
            // On the way back each thing is as old as it was when the end began, less what the way back has run
            // through; one back at its first frame is no longer shown.
            if r.back != nil {
                for id in shown {
                    if let age = backAge(of: id, in: r, at: t), age > 0 {
                        since[id] = t - age
                    } else {
                        shown.remove(id)
                        since[id] = nil
                        shownAt[id] = nil
                    }
                }
            }
        }
        // What a set-aside run's begun steps show and hide, under what the script that has him does, each at the time
        // it was shown.
        if let a = aside {
            let its = shown.union(hidden)
            let set = Self.played(a.run, through: a.run.begun)
            for id in set.shown where !its.contains(id) {
                shown.insert(id)
                since[id] = set.since[id]
                shownAt[id] = set.shownAt[id]
            }
            hidden.formUnion(set.hidden.subtracting(its))
        }
        // What plays out, under what the script that has him shows and hides: an item that script shows or hides is
        // its. Its steps begin by their offsets, since he is not there for them.
        if let p = playingOut, t - p.start >= p.total { playingOut = nil }
        if let p = playingOut {
            let out = Self.played(p, through: max(p.begun, Self.state(of: p, at: t).index), only: playsOut)
            let its = shown.union(hidden)
            for id in out.shown where !its.contains(id) {
                shown.insert(id)
                since[id] = out.since[id]
                shownAt[id] = out.shownAt[id]
            }
            hidden.formUnion(out.hidden.subtracting(its))
        }
        // What the passage's steps up to the one in charge show and hide, over what the script that has him does: an
        // item the passage shows or hides is its.
        if let v = passage {
            let own = Self.played(v.run, through: v.run.begun)
            let its = own.shown.union(own.hidden)
            shown.subtract(its)
            hidden.subtract(its)
            for id in its {
                since[id] = own.since[id]
                shownAt[id] = own.shownAt[id]
            }
            shown.formUnion(own.shown)
            hidden.formUnion(own.hidden)
        }
        var withheld = Set<String>()
        if let r = running { Self.withhold(&withheld, of: r) }
        if let a = aside { Self.withhold(&withheld, of: a.run) }
        if pendingCatch || tripsOwed > 0, let tenth = tenthScript, let steps = doc.scripts[tenth]?.steps {
            for step in steps { withheld.formUnion(step.show) }
        }
        withheld.subtract(shown)
        // One of cozydev's own has him, and its step is in charge once it no longer waits for him.
        let own = scripted ? running?.own : nil
        let name = beckon != nil ? "beckon" : alarmActive ? "alarm" : own?.rawValue ?? current.map { doc.routine[$0].name }
        // The theme's script that has him, as `lastScript` names it, unless it is one of cozydev's own; on a script
        // edge, the passage's script.
        let script = man.passage?.script ?? (scripted && running?.own == nil ? running?.name : nil)
            ?? (fetching ? aside?.run.name : nil)
        var output = DirectorOutput(
            man: man, light: light, lightSweeps: sweeps, shown: shown, shownSince: since, withheld: withheld,
            hiddenItems: hidden, routine: name, script: script, ride: ridden, klump: klumpPlacement, face: face,
            shownAt: shownAt, laid: laid,
            leaving: descent == nil && departure?.pose == .stand || own != nil && !waiting && atRest, own: own,
            faceSince: own == .yawn && face == .zz ? OwnScripts.zzSince(yawnFrom: running?.start ?? 0) : 0,
            smalls: smalls, garden: garden, gardenInFront: gesture != nil,
            // As he is finally drawn: a moment drawn over his pose, or a hidden step, has nothing in his hands.
            carried: carried.flatMap { man.pose == $0.held.pose && !man.hidden && man.moment == nil ? $0 : nil })
        runCourses(
            &output, world: world, signals: signals, at: t, behind: behind,
            colour: running?.alarm != nil ? running!.colour : .off)
        if let (ids, light) = inLight, light != .off {
            for id in ids where output.shown.contains(id) && output.aloft[id] == nil { output.itemLights[id] = light }
        }
        // In his hands also where this frame draws none: inside, on a passage (drawn as its script has him; with a
        // thing only ever a way out, since the reader refuses a step that carries into a nest, so the halt plays it
        // to the foot), and under a moment drawn over his pose. A step whose own pose holds nothing still has nothing
        // in his hands.
        inHands = self.carrying.flatMap {
            $0.revealed && (output.carried != nil || man.inside || man.passage != nil || man.moment != nil && carried != nil)
                ? $0.thing : nil
        }
        if let a = aside {
            output.down = setDown(a, at: t)
            if output.down != nil { output.carried = nil }
            // Stopping, setting it down until it stands on the ground, and taking it up once it is off it, the thing is
            // in his hands.
            if a.phase == .stopping || (setDownTick(at: t) != nil || pickUpTick(at: t) != nil) && output.down == nil {
                inHands = a.thing
            }
        }
        // Only an alarm's run, what it let go or the sending's run has a tail, so a theme without either script asks
        // nothing here.
        if running?.alarm != nil || !aloft.isEmpty || running?.sendMark != nil {
            let tail = alarmTail(at: t)
            output.alarmTail = tail > 0 ? tail : nil
            output.alarmRests = alarmActive && aloft.isEmpty && running.map { $0.heldAt != nil && !$0.ending } == true
        }
        return output
    }

    /// What a run shows at a step not yet begun, or at one played unseen.
    private static func withhold(_ withheld: inout Set<String>, of r: Running) {
        for step in r.steps.dropFirst(r.begun + 1) { withheld.formUnion(step.show) }
        for i in r.unseen where r.steps.indices.contains(i) { withheld.formUnion(r.steps[i].show) }
    }

    /// The scene seconds the alarm's run and what it let go would need were the wait over now
    /// (`DirectorOutput.alarmTail`): the longest time left of anything aloft, or the run's part if longer; or what is
    /// left of the sending's run.
    private func alarmTail(at t: TimeInterval) -> TimeInterval {
        var tail = 0.0
        for (id, up) in aloft {
            guard let length = courses[id]?.length else { continue }
            for thing in up { tail = max(tail, length - (t - thing.since)) }
        }
        if let r = running, r.alarm != nil { tail = max(tail, runTail(r, at: t)) }
        // The sending's run plays to its end, which may outlast the swarm's own motion.
        if let r = running, r.sendMark != nil { tail = max(tail, r.total - (t - r.start)) }
        return tail
    }

    /// The seconds an alarm run's end would play from here, as `updateScripts` plays it. One on its way back plays
    /// until the oldest thing it shows is back at its first frame. One whose first step has not begun is dropped at once.
    /// One not yet lit would go back over the share of its steps before `lit` it has played, in its `back` step's
    /// seconds. One lit plays on to its `back` step, passing over what is left of `held`, and what those steps would
    /// let go then runs its course after them: the course is counted from the end of the steps, which is longer than
    /// it will be, never shorter.
    private func runTail(_ r: Running, at t: TimeInterval) -> TimeInterval {
        guard let marks = doc.scripts[r.name]?.alarmMarks else { return 0 }
        if let back = r.back {
            let rate = backRate(of: r)
            guard rate.isFinite, rate > 0 else { return 0 }
            let oldest = back.ages.keys.map { backAge(of: $0, in: r, at: t) ?? 0 }.max() ?? 0
            return max(0, oldest) / rate
        }
        guard r.begun >= 0 else { return 0 }
        if r.begun < marks.lit {
            let before = Self.offset(of: marks.lit, in: r)
            guard before > 0 else { return 0 }
            let share = min(max((t - r.start) / before, 0), 1)
            return Self.duration(r.steps[marks.back]) * share
        }
        let index = Self.state(of: r, at: t).index
        guard index < marks.back else { return 0 }
        var left = index == marks.held ? 0 : max(0, Self.offset(of: index + 1, in: r) - (t - r.start))
        var course = 0.0
        for i in (index + 1)..<marks.back where i != marks.held && !r.unseen.contains(i) {
            left += Self.duration(r.steps[i])
            for id in r.steps[i].show where alarmCourses.contains(id) {
                course = max(course, courses[id]?.length ?? 0)
            }
        }
        return left + course
    }

    /// The things that run their course (`LayerItem.runsItsCourse`). A showing of one is judged once, on the update
    /// its step begins, with its condition read then as the engine would read it; if it holds and the showing has time
    /// left, the thing is on its course from that step's start to its end, and the output shows it on every update
    /// until then, whether or not a script still shows it: the grill let go, a script the alarm let go, the condition
    /// no longer holding. A step of a script that hides it ends it; a showing that comes while it runs is used up, so
    /// it never starts over mid-way. When the clock goes back, a course begun after the new time ends, and showings
    /// judged after it are judged again, however small the step back.
    ///
    /// A thing an alarm's script shows (`alarmCourses`) differs: its round shows it again while the last one is still
    /// up, so a showing that holds starts a course of its own beside those under way, in `colour`, the light the run
    /// has; with `Caps.aloft` already up the oldest ends. Its courses end only at their length or when the clock goes
    /// back past their start: the round's next step that hides it must not take down what is already in the air.
    private mutating func runCourses(
        _ output: inout DirectorOutput, world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval, behind: Bool,
        colour: AlarmLight
    ) {
        guard !courses.isEmpty else { return }
        // Any step back, even within a still frame's slack, may end a course begun after the new time (below); its
        // showing must then be judged again when the time passes its start, or it would be used up unseen.
        if behind { judged = judged.filter { $0.value <= t } }
        for (id, course) in courses {
            if alarmCourses.contains(id) {
                runAloft(id, length: course.length, when: course.when, &output, world: world, signals: signals, at: t,
                    colour: colour)
                continue
            }
            if let running = onCourse[id],
                t < running.since || t - running.since >= course.length || output.hiddenItems.contains(id)
            {
                onCourse[id] = nil
            }
            if output.shown.contains(id), let showing = output.shownSince[id], judged[id] != showing {
                judged[id] = showing
                let age = t - showing
                if onCourse[id] == nil, age >= 0, age < course.length,
                    course.when.map({ output.holds($0, world: world, signals: signals) }) ?? true
                {
                    onCourse[id] = (showing, output.shownAt[id])
                }
            }
            output.shown.remove(id)
            output.shownSince[id] = nil
            output.shownAt[id] = nil
            if let running = onCourse[id] {
                output.shown.insert(id)
                output.onCourse.insert(id)
                output.shownSince[id] = running.since
                output.shownAt[id] = running.at
            }
        }
    }

    /// One thing an alarm's script shows that runs its course (`runCourses`): its courses under way, each judged
    /// showing adding one, and the output showing it from the newest's step while any is up.
    private mutating func runAloft(
        _ id: String, length: TimeInterval, when: StateCondition?, _ output: inout DirectorOutput, world: WorldSnapshot,
        signals: SceneSignals, at t: TimeInterval, colour: AlarmLight
    ) {
        var up = aloft[id] ?? []
        up.removeAll { t < $0.since || t - $0.since >= length }
        if output.shown.contains(id), let showing = output.shownSince[id], judged[id] != showing {
            judged[id] = showing
            let age = t - showing
            if age >= 0, age < length, when.map({ output.holds($0, world: world, signals: signals) }) ?? true {
                let cap = SceneDocReader.Caps.aloft
                // Oldest first, by when each was let go, should a clock gone back have judged an earlier one again;
                // past the cap the oldest go, which may be this one.
                let at = up.firstIndex { $0.since > showing } ?? up.count
                let drop = max(0, up.count + 1 - cap)
                if at >= drop {
                    up.removeFirst(drop)
                    // The drawing tells them apart by `number % cap`; after a clock gone back what is left up need
                    // not be the last ones let go, so the next number is one whose copy no other thing up has.
                    var number = letGos[id, default: 0]
                    while up.contains(where: { $0.number % cap == number % cap }) { number += 1 }
                    letGos[id] = number + 1
                    up.insert((number, showing, output.shownAt[id], colour), at: at - drop)
                }
            }
        }
        aloft[id] = up.isEmpty ? nil : up
        output.shown.remove(id)
        output.shownSince[id] = nil
        output.shownAt[id] = nil
        guard let newest = up.last else { return }
        // A step that hides it ends none of its courses, so what is in the air is not hidden either: the drawing
        // skips anything hidden before it looks at what is shown.
        output.hiddenItems.remove(id)
        output.shown.insert(id)
        output.onCourse.insert(id)
        output.shownSince[id] = newest.since
        output.shownAt[id] = newest.at
        output.aloft[id] = up.map { Aloft(number: $0.number, since: $0.since, light: $0.light) }
    }

    // MARK: The garden and his conjuring

    /// Where he conjures: the theme's `conjure` spot when his graph holds the place and the theme has a garden,
    /// with the side the garden lies on from there, which he faces.
    private func conjuringSpot() -> (place: String, facingRight: Bool)? {
        guard let place = doc.spots?.conjure, let point = graph.point(place), let (a, b) = gardenEnds() else { return nil }
        return (place, a.x + b.x >= 2 * point.x + ManSprites.pointSize.width)
    }

    /// The tally takes the app's count, as it does on every update, and what ends the conjuring before anything
    /// else is asked ends it: a scene clock that went back, a garden with nothing left for the gesture he is in,
    /// and an update without everyday motion.
    ///
    /// A scene clock that went back would stall what rises, which is timed on it: everything seen so far stands
    /// and the conjuring is over. A count that fell, and one seen after the window was not drawn, the tally shows
    /// at once: mid-gesture the conjuring is over then, and on his way he walks on, for a commit may come before
    /// he is there. Without everyday motion he cannot be seen to walk or gesture, so the conjuring ends, unlike
    /// his tea: when the scene moves again he does not walk down to conjure what has come up meanwhile.
    private mutating func seeGarden(
        signals: SceneSignals, date: Date, wentBack: Bool, everyday: Bool, at t: TimeInterval
    ) {
        if wentBack {
            tally.showAll()
            roseAt = nil
            if running?.own == .conjure { letGo(at: t) }
        }
        let pending = tally.waiting > 0 || tally.show?.rising != nil
        tally.see(commits: signals.commits, up: signals.gardenUp, commitAt: signals.commitAt, at: date)
        if tally.waiting > 0 || tally.show?.rising != nil {
            talliedMoment = signals.commitAt
        } else if pending, running?.own == .conjure, gesture != nil {
            letGo(at: t)
        }
        if let asked = signals.conjureAskedAt, asked != seenConjureAsk {
            seenConjureAsk = asked
            tally.forgetSetOff()
        }
        if running?.own == .conjure, !everyday { letGo(at: t) }
    }

    /// What of the tally comes up on this update, once it is known whether the conjuring has him and whether
    /// his gesture has begun. What has finished rising stands first, so that what waits can follow it.
    ///
    /// While the conjuring has him nothing rises but at his gesture, however long a commit has waited:
    /// `OwnScripts.conjureRiseAfter` into it everything that waits rises, his doing. A commit that comes after
    /// that waits out the script.
    ///
    /// While it does not have him, what waits comes up of itself as soon as he is not to come: the conjuring had
    /// him at the last update and has ended or been cut (`cut`), everyday motion cannot come back, the theme
    /// cannot conjure, he set off within his ten minutes, or the wait has lasted its two minutes
    /// (`GardenTally.waitedOut`). Until then it waits.
    ///
    /// On an update without everyday motion nothing is seen to rise: once anything rises, everything seen stands.
    /// The sparks' moment is his gesture's, and gone with it.
    private mutating func tendGarden(cut: Bool, date: Date, at t: TimeInterval, everyday: Bool, canReturn: Bool) {
        let unsettled = tally.show?.rising != nil
        tally.settle(at: t, frameSeconds: OwnScripts.conjureSprout, frames: 1)
        if running?.own == .conjure {
            if let g = gesture, !g.rose, t >= g.from + OwnScripts.conjureRiseAfter, tally.show?.rising == nil {
                // From its moment in the gesture, or from now when an earlier rising held it back.
                tally.rise(at: unsettled ? t : g.from + OwnScripts.conjureRiseAfter, conjured: true)
                gesture?.rose = true
            }
        } else if tally.waiting > 0,
            cut || !canReturn || conjureSpot == nil || !tally.wantsHim(at: date) || tally.waitedOut(at: date)
        {
            tally.rise(at: risingTime(at: t, date: date), conjured: false)
        }
        if !everyday, tally.show?.rising != nil { tally.showAll() }
        tally.sparks(since: gesture.map { $0.from + OwnScripts.conjureSparksAfter })
        if let rising = tally.show?.rising { roseAt = rising.since }
    }

    /// The scene time commits that come up of themselves begin to rise at. A commit seen within the time its
    /// sprout takes rises from the scene time its moment falls at, and an older one from now. Commits with no
    /// moment, or one more than a second ahead of the clock, have nothing to time a sprout from: at a time that
    /// is no number the tally has them stand at once.
    private func risingTime(at t: TimeInterval, date: Date) -> TimeInterval {
        guard let since = tally.waitingSince else { return .infinity }
        let age = date.timeIntervalSince(since)
        guard age >= -1 else { return .infinity }
        return age < OwnScripts.conjureSprout ? t - max(age, 0) : t
    }

    /// What the direction shows of the garden: the tally's show, and, when nothing of the tally's rises or
    /// waits, the sprout of a commit's moment alone (`momentsSprout`). That is a moment the tally never had a
    /// commit waiting or rising at: the count already stood when it came, as in a window's first sight of the
    /// day's garden, so its commit has not come up before and does not come up again.
    private mutating func gardenShown(signals: SceneSignals, date: Date, at t: TimeInterval) -> GardenShow {
        guard let show = tally.show else { return GardenShow(up: 0) }
        guard show.rising == nil, tally.waiting == 0, gesture == nil, signals.commitAt != talliedMoment else { return show }
        let sprout = Self.momentsSprout(signals: signals, date: date, at: t)
        guard let rising = sprout.rising, rising.to == show.up else { return show }
        roseAt = rising.since
        return sprout
    }

    /// The garden as the app's count has it, with the sprout of its newest commit's moment: every commit stands,
    /// and the newest, when the count says it came
    /// within the time a sprout takes (`OwnScripts.conjureSprout`), rises alone from the scene time its moment
    /// falls at. A count at which nothing comes up or grows (none, and any past the full garden) only stands,
    /// as does a commit whose moment is ahead of the clock.
    static func momentsSprout(signals: SceneSignals, date: Date, at t: TimeInterval) -> GardenShow {
        let commits = min(max(signals.commits, 0), GardenState.full)
        guard GardenLayout.newest(commits: signals.commits) != nil, let came = signals.commitAt else {
            return GardenShow(up: commits)
        }
        let age = date.timeIntervalSince(came)
        guard age >= 0, age < OwnScripts.conjureSprout else { return GardenShow(up: commits) }
        return GardenShow(up: commits - 1, rising: .init(to: commits, since: t - age, step: 0, conjured: false))
    }

    // MARK: The small klumps

    /// How far outside the layer's side the small klumps run when the theme has no door: clear of it with their box.
    static let outside = 8.0

    /// The top middle of his cap, as the klump has it when it sits there: his box's top row, centred on him.
    private static func capTop(of man: ManPlacement) -> (x: Double, y: Double) {
        (Double(man.x) + Double(ManSprites.pointSize.width) / 2, Double(man.feetRow - ManSprites.pointSize.height))
    }

    /// His spot at each end of every door and hidden edge of a graph.
    /// A script edge's nest is no door: the small klumps neither leave nor come home by it. Nor is a hidden edge whose
    /// way stays in sight (a ladder): he is seen all along it, so it leads nowhere out of sight.
    private static func doorEnds(of graph: PlaceGraph) -> [(x: Int, y: Int)] {
        graph.edges.filter { $0.resolved && ($0.kind == .hidden || $0.kind == .door) && $0.ways?.inSight != true }
            .flatMap { [$0.a, $0.b] }
            .compactMap { graph.point($0) }
    }

    /// Where the small klumps leave and come back, as the middle of their feet: the middle of his feet were he at
    /// the end of a door or a hidden edge that is nearest where he stands, the first of them in the theme's order
    /// when two are as near. In a theme with no such edge, `outside` points past the nearer side of the layer on
    /// his feet's row.
    private func wayOut(from man: ManPlacement) -> (x: Double, y: Double) {
        let half = Double(ManSprites.pointSize.width) / 2
        func away(_ p: (x: Int, y: Int)) -> Int {
            (p.x - man.x) * (p.x - man.x) + (p.y - man.feetRow) * (p.y - man.feetRow)
        }
        var nearest: (x: Int, y: Int)?
        for end in doorEnds where nearest.map({ away(end) < away($0) }) ?? true { nearest = end }
        if let nearest { return (Double(nearest.x) + half, Double(nearest.y)) }
        let middle = Double(man.x) + half
        return (middle < Double(graph.width) / 2 ? -Self.outside : Double(graph.width) + Self.outside, Double(man.feetRow))
    }

    // MARK: The klump and his face

    /// His brace and every pose of a gust.
    static let sheltering: Set<ManPose> = [.brace, .slip, .tumble, .blown, .flail, .climb, .roll]

    /// Whether the klump is out, seated on his cap. This is the one place that says when it shows: while his
    /// conjuring gesture runs, his arms and his look, he standing in sight on no way, in dry weather. Another moment
    /// it should come out for is another line here. Rain and a storm keep it under, as they always have, and so does
    /// everything he does of himself and everything a theme has him do.
    private func klumpIsOut(_ man: ManPlacement, world: WorldSnapshot) -> Bool {
        gesture != nil && !man.hidden && man.way == nil && !world.storm
            && !world.wet
    }

    /// The klump is wanted on his cap while it is out (`klumpIsOut`) and under it at every other time, lifted by a
    /// visitor or not. The two are one spot: it rises through the cap's top and sinks back, and with the cap it goes
    /// wherever he does, so it never hops and is never left behind.
    private mutating func updateKlump(
        man: ManPlacement, world: WorldSnapshot, at t: TimeInterval, still: Bool
    ) -> KlumpPlacement {
        let want: Klump.Want = klumpIsOut(man, world: world) ? .onCap(man) : .underCap(man)
        // Made under his cap where he is, which nobody has seen it leave.
        let first = klump == nil
        if first {
            klump = Klump(at: ManSpot(x: man.x, feetRow: man.feetRow))
            klump!.resize(layerWidth: graph.width)
        }
        // Inside a door or a hidden edge, and on the update he shows again, it is carried with him, unseen. A
        // script's hidden step is not the walker's: he stands where he stood, and it is under his cap there.
        let carried = man.inside || lastMan?.inside == true
        return klump!.update(want: want, at: t, still: still || first, carried: carried)
    }

    private static func sleeps(_ man: ManPlacement) -> Bool { man.pose == .sleep || man.pose == .lie }

    /// The garden's two ends in the layer's pixels, left then right, where the theme put them and the scene draws
    /// them (`DocScene.gardenLine`). Not through his graph: that holds a place to where his box fits in the layer,
    /// and a garden's end is no place of his to stand at, so an end near the layer's edge would be moved.
    private func gardenEnds() -> (a: (x: Int, y: Int), b: (x: Int, y: Int))? {
        guard let garden = doc.spots?.garden, garden.count == 2,
            let a = doc.places[garden[0]], let b = doc.places[garden[1]]
        else { return nil }
        let left = a.spot(width: graph.width, horizonRow: graph.horizonRow)
        let right = b.spot(width: graph.width, horizonRow: graph.horizonRow)
        // The bounds the reader holds a garden to; one a doc built in code breaks is no garden, as for the scene.
        guard (1...Spots.gardenLength).contains(right.x - left.x), abs(left.y - right.y) <= Spots.gardenRise
        else { return nil }
        return (left, right)
    }

    /// Notes when a beckon begins, another tab's included, and when it ends. His face is happy, from that update, only
    /// when the beckon ended because you went to its tab: that tab is the selected one now,
    /// so the signals' own wait is the beckon's, begun at the same moment (`AlarmChoice` takes both from the tab's
    /// `waitingSince`). A beckon that just ends, at 30 minutes or with its tab closed, or that the selected tab's own
    /// wait outranks, gives no happy face.
    /// True on the update that makes his face happy.
    private mutating func noteBeckon(_ beckon: Beckon?, signals: SceneSignals, at t: TimeInterval) -> Bool {
        var happy = false
        if let beckon {
            if beckonStart == nil || beckonSince != beckon.since {
                beckonStart = t
                beckonSince = beckon.since
            }
            happyUntil = nil
        } else if beckonStart != nil {
            if signals.waiting != .none, signals.waitingSince != nil, signals.waitingSince == beckonSince {
                happyUntil = t + Self.happySeconds
                happy = true
            }
            beckonStart = nil
            beckonSince = nil
        }
        return happy
    }

    /// His face: a glance up when a tab starts to beckon and now and then while it does, a happy face when you go to
    /// it, and otherwise the selected tab's agent, as `FaceChooser` orders them. A still scene shows neither a
    /// glance nor the happy face: they are moments, and a still image would hold one long after it. `zz` is his
    /// yawn's alone: it is on his screen while he is shown in `yawn` and at no other time, since it is drawn to
    /// fit that pose's screen.
    private mutating func updateFace(man: ManPlacement, signals: SceneSignals, at t: TimeInterval, still: Bool) -> ManFace {
        var glanceUntil: TimeInterval?
        if let start = beckonStart, let end = Self.glance(at: t - start, seed: seed) { glanceUntil = start + end }
        return faces.face(
            signals: signals, asleep: Self.sleeps(man), yawning: man.pose == .yawn,
            glanceUntil: still ? nil : glanceUntil,
            happyUntil: still ? nil : happyUntil, at: t)
    }

    /// The end of the glance `elapsed` seconds into a beckon falls in, from the beckon's start; nil outside one. The
    /// first starts with the beckon. Glance n after it starts at n × `glanceEvery`, moved by a hash of n and the seed;
    /// a start can fall into the slot before or after its own, so the three slots round `elapsed` are asked.
    static func glance(at elapsed: TimeInterval, seed: UInt64) -> TimeInterval? {
        guard elapsed.isFinite, elapsed >= 0 else { return nil }
        if elapsed < glanceSeconds { return glanceSeconds }
        let slot = Int(min(elapsed / glanceEvery, 1e12).rounded(.down))
        for n in max(slot - 1, 1)...max(slot + 1, 1) {
            let start = Double(n) * glanceEvery + glanceJitter * (2 * FaceChooser.unit(n, seed: seed) - 1)
            if elapsed >= start && elapsed < start + glanceSeconds { return start + glanceSeconds }
        }
        return nil
    }

    // MARK: The routine

    /// The first entry whose atoms hold, taken at once the first time and otherwise once the one he is
    /// in has kept him `dwell`. An update where none holds keeps the entry he is in.
    private mutating func selectRoutine(world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval) {
        // `lit` is the lantern as the last update left it; while it is on the alarm has him whatever the entry. So is
        // what is laid out of a waiting tenth's script.
        let laid = tenthWaits ? laid : nil
        guard
            let wanted = doc.routine.firstIndex(where: {
                $0.when.holds(world: world, signals: signals, lit: lit, laid: laid)
            })
        else { return }
        if current == nil || (wanted != current && t - currentSince >= Self.dwell) {
            if wanted != current { currentSince = t }
            current = wanted
        }
    }

    private mutating func routineIntent(at t: TimeInterval) -> Intent {
        guard let i = current else { return Intent() }
        let entry = doc.routine[i]
        if let name = entry.track, let track = sortedTracks[name], !track.keys.isEmpty {
            return trackIntent(name: name, track: track, at: t)
        }
        return Intent(place: entry.place, pose: entry.pose, facingRight: entry.facingRight)
    }

    /// A track plays on the scene's clock, looping. A key with `walk` sends him so that he arrives at the key's
    /// time (he sets off its walking time before it, but not before the key ahead of it); a key without sets
    /// the pose where he stands.
    private mutating func trackIntent(name: String, track: Track, at t: TimeInterval) -> Intent {
        let key = track.keys[activeKey(name: name, track: track, at: t).index]
        return Intent(
            place: key.walk ? key.place : nil, keyPlace: key.place, pose: key.pose, frame: key.frame,
            facingRight: key.facingRight)
    }

    /// The key of a routine's track in charge at `t`, with the time on the track's own clock and the number of the
    /// loop it is in.
    private mutating func activeKey(name: String, track: Track, at t: TimeInterval)
        -> (index: Int, phase: Double, loop: Int)
    {
        let keys = track.keys
        let leads: [Double]
        if let cached = trackLeads[name], cached.count == keys.count {
            leads = cached
        } else {
            leads = keys.indices.map { i in
                guard keys[i].walk else { return 0 }
                // From where he stands: the last walk key before this one, round the loop, else the key before.
                let back = (1..<keys.count).map { (i + keys.count - $0) % keys.count }
                let from = keys[back.first { keys[$0].walk } ?? (i + keys.count - 1) % keys.count].place
                let scratch = Walker(graph: graph, at: from)
                return scratch.seconds(to: keys[i].place, run: false) ?? 0
            }
            trackLeads[name] = leads
        }
        let looping = track.loop > 0 && track.loop.isFinite
        var phase = looping ? t.truncatingRemainder(dividingBy: track.loop) : 0
        if phase < 0 { phase += track.loop }
        let loop = looping ? Int(min(max((t / track.loop).rounded(.down), -1e15), 1e15)) : 0
        var active = keys.count - 1
        for i in keys.indices {
            let ahead = i > 0 ? keys[i - 1].t : 0
            let trigger = keys[i].walk ? max(ahead, keys[i].t - leads[i]) : keys[i].t
            if trigger <= phase { active = i }
        }
        // A walk key at the start of the loop may set off before the loop wraps.
        let early = keys[0].t - leads[0]
        if keys[0].walk, early < 0, phase >= max(keys[keys.count - 1].t, track.loop + early) { active = 0 }
        return (active, phase, loop)
    }

    /// Where the walker is made when nothing names a place: the routine's first place, else the doc's first.
    private var startPlace: String {
        doc.routine.lazy.compactMap(\.place).first ?? doc.places.keys.sorted().first ?? doc.alarm.place
    }

    /// Where he goes back to from off the graph, after a resize changed the edges under him, when what is in charge
    /// names no place: the last place he was sent to, the routine's place, the place of the routine's track key though
    /// it does not walk, and last where the walker is made, the first of them on the graph. `skippingLast` leaves out
    /// the last place he was sent to: where he is sent out from the railing with the mug, the tea left him there.
    private mutating func placeBack(at t: TimeInterval, skippingLast: Bool = false) -> String? {
        let routine = routineIntent(at: t)
        return [skippingLast ? nil : lastPlace, routine.place, routine.keyPlace, startPlace].lazy.compactMap { $0 }
            .first { self.graph.point($0) != nil }
    }

    // MARK: Scripts

    private static func state(of r: Running, at t: TimeInterval) -> (index: Int, step: ScriptStep?) {
        guard !r.steps.isEmpty else { return (0, nil) }
        // On the way back its step marked `back` has him whatever the clock says: the steps before it stopped.
        if r.back != nil, let i = r.steps.firstIndex(where: { $0.alarm == .back }) { return (i, r.steps[i]) }
        let elapsed = max(0, t - r.start)
        var end = 0.0
        for (i, step) in r.steps.enumerated() {
            end += duration(step)
            if elapsed < end { return (i, step) }
        }
        return (r.steps.count - 1, r.steps[r.steps.count - 1])
    }

    /// His skis while a step that carries them is in charge (`carried`, `ScriptStep.carry`), and on no other update,
    /// so nothing of them outlives the step: under his arm in `skiCarry` for `skis`, on his back in `skiBack` for
    /// `skisOnBack`. His walk and his run are the pose's walk on the walker's frame; his turn is its turn; where he
    /// stands in no pose of the step's own (`ownPose`), and in his look before he sets off, he stands with them; and
    /// where he stands for a tick between two edges he keeps the frame he walked in. On a way in `ladder` with them on
    /// his back he climbs in `ladderCarry`, at the way's frame. A look before setting off that had them, once no step
    /// that carries them is in charge, stands him without.
    private func showSkis(
        _ man: inout ManPlacement, carried: Carried?, at t: TimeInterval, atRest: Bool, ownPose: Bool
    ) {
        // On a passage he is drawn as its script has him, with nothing under his arm.
        guard descent == nil, !man.hidden, man.passage == nil else { return }
        let back = carried == .skisOnBack
        guard back || carried == .skis else {
            if departure != nil, man.pose == .skiCarry || man.pose == .skiBack { man.show(.stand, facingRight: nil, at: t) }
            return
        }
        let pose: ManPose = back ? .skiBack : .skiCarry
        let walk = back ? ManSkiBack.walk : ManSkiCarry.walk
        let stand = back ? ManSkiBack.stand : ManSkiCarry.stand
        let turn = back ? ManSkiBack.turn : ManSkiCarry.turn
        let strides = stand - walk
        let walked = lastMan.flatMap { $0.pose == pose && $0.frame < stand ? $0.frame : nil }
        switch man.pose {
        case .walk, .run:
            man.show(pose, facingRight: nil, at: t, frame: walk + man.frame % strides)
        case .turn:
            man.show(pose, facingRight: nil, at: t, frame: turn)
        case .ladder where back:
            man.show(.ladderCarry, facingRight: nil, at: t, frame: man.frame)
        case .stand where departure == nil && !atRest:
            man.show(pose, facingRight: nil, at: t, frame: walked ?? stand)
        case .stand where departure != nil || !ownPose:
            man.show(pose, facingRight: nil, at: t, frame: stand)
        case let held where held == pose && departure != nil:
            man.show(pose, facingRight: nil, at: t, frame: stand)
        default:
            break
        }
    }

    /// One of the theme's things in his hands while a step that carries it (`ScriptStep.carry` naming the theme's
    /// things) is in charge, and on no other update. The thing is the first the step names whose `when` holds as the
    /// step begins, kept for the step. When his way to the step's place then passes a door or a hidden edge it shows
    /// only from the first tick he was out of sight there, so he goes in empty-handed and comes out with it; else from
    /// the step's start. While it shows, his walk, run, turn and standing are `hold` or `lead` after how he holds it, as
    /// `showSkis` has them for his skis; a pose of the step's own at rest shows nothing carried. What it returns is the
    /// thing as he is drawn with it: nil whenever his pose is not the one it is held in.
    private mutating func showCarried(
        _ man: inout ManPlacement, scripted: Bool, world: WorldSnapshot, signals: SceneSignals, run: Bool,
        at t: TimeInterval, atRest: Bool, ownPose: Bool
    ) -> CarriedDraw? {
        guard scripted, let r = running, case .things(let names)? = Self.state(of: r, at: t).step?.carry else {
            carrying = nil
            // Stopping, he has the set-aside script's thing in his hands as its step drew him, so he comes out of a
            // door with it; once it stands on the ground they are empty.
            if let a = aside, a.phase == .stopping {
                return hold(&man, a.thing, at: t, atRest: atRest, ownPose: false)
            }
            if let a = aside, let n = setDownTick(at: t) { return showSetDown(&man, a, tick: n, at: t) }
            if let a = aside, let n = pickUpTick(at: t) { return showPickUp(&man, a, tick: n, at: t) }
            // A look before setting off that had a thing, once no step that carries one is in charge, stands him
            // without it, as his skis' does.
            if departure != nil, man.pose == .hold || man.pose == .lead { man.show(.stand, facingRight: nil, at: t) }
            return nil
        }
        let s = Self.state(of: r, at: t)
        if carrying?.script != r.name || carrying?.opened != r.opened || carrying?.index != s.index {
            // The run's thing, whose set-down place it goes to, when this step names it; else the step's own choice.
            let thing = r.carriedChosen && r.carriedThing.map(names.contains) == true
                ? r.carriedThing : chooseCarried(names, world: world, signals: signals)
            // The way to the step's place as the walker would take it, though he may still look toward it first.
            var way = walker!
            if let place = stepPlace(s.step, of: r) { way.go(to: place, run: run) }
            carrying = (r.name, r.opened, s.index, thing, !way.routeHides())
        }
        if man.wasInside { carrying?.revealed = true }
        guard let id = carrying?.thing, carrying?.revealed == true else { return nil }
        return hold(&man, id, at: t, atRest: atRest, ownPose: ownPose)
    }

    /// He is drawn with the thing in his hands (`showCarried`): his walk, run, turn and standing in `hold` or `lead`.
    /// What it returns is the thing as he is drawn with it: nil whenever his pose is not the one it is held in.
    private func hold(
        _ man: inout ManPlacement, _ id: String, at t: TimeInterval, atRest: Bool, ownPose: Bool
    ) -> CarriedDraw? {
        // On a passage he is drawn as its script has him, with nothing in his hands; the step's choice is kept for
        // when he is off it.
        guard man.passage == nil, let thing = doc.carried[id] else { return nil }
        let pose = thing.held.pose
        let (walk, stand, turn) = thing.held == .arms
            ? (ManHold.walk, ManHold.stand, ManHold.turn) : (ManLead.walk, ManLead.stand, ManLead.turn)
        if descent == nil, !man.hidden {
            let strides = stand - walk
            let walked = lastMan.flatMap { $0.pose == pose && $0.frame < stand ? $0.frame : nil }
            switch man.pose {
            case .walk, .run:
                man.show(pose, facingRight: nil, at: t, frame: walk + man.frame % strides)
            case .turn:
                man.show(pose, facingRight: nil, at: t, frame: turn)
            case .stand where departure == nil && !atRest:
                man.show(pose, facingRight: nil, at: t, frame: walked ?? stand)
            case .stand where departure != nil || !ownPose:
                man.show(pose, facingRight: nil, at: t, frame: stand)
            case .hold where departure != nil, .lead where departure != nil:
                // His look before setting off keeps the pose he walked in; it stands him with the thing, not on a
                // walking frame of the clock's.
                man.show(pose, facingRight: nil, at: t, frame: stand)
            default:
                break
            }
        }
        return man.pose == pose && !man.hidden ? CarriedDraw(id: id, held: thing.held) : nil
    }

    /// The passage he is on as its script has him, read afresh from `ManPlacement.passage` each update: its script's
    /// steps as a run whose step in charge is the one a hair past (tick − 1) / 24 seconds in, every step up to it
    /// begun at the nest's point and on the first tick it was in charge; and the pose, frame and facing he is drawn
    /// in, the step's or, for a step that names no pose, the nearest earlier step's that does, else the pose and
    /// frame he began the passage in (`passageRest`). Nil off a passage, or for a script the doc does not have.
    private func passageView(of man: ManPlacement, at t: TimeInterval) -> (
        run: Running, pose: ManPose, frame: Int?, facingRight: Bool?
    )? {
        guard let p = man.passage, let steps = doc.scripts[p.script]?.steps, !steps.isEmpty else { return nil }
        let perSecond = Walker.ticksPerSecond
        // The scene's tick its first tick fell on, counted in whole ticks as the walker counts them, so an update a
        // little early or late gives each step the same time to the last bit, and a still scene that holds him on a
        // tick moves none of them.
        let first = passageRest?.first
            ?? (min(max(t * perSecond + 1e-9, 0), 1e15)).rounded(.down) - Double(max(p.tick, 1) - 1)
        let began = first / perSecond
        var r = Running(
            name: p.script, steps: steps, start: began - 1e-9, opened: began,
            total: steps.reduce(0) { $0 + Self.duration($1) })
        let index = Self.state(of: r, at: (first + Double(max(p.tick, 1) - 1)) / perSecond).index
        let spot = graph.point(p.nest).map { ManSpot(x: $0.x, feetRow: $0.y) }
            ?? ManSpot(x: man.x, feetRow: man.feetRow)
        for i in 0...index {
            r.beganAt[i] = spot
            r.beganPlace[i] = p.nest
            // The first tick a hair past the step's offset.
            let tick = max(0, ((Self.offset(of: i, in: r) - 1e-9) * perSecond).rounded(.up))
            r.beganTime[i] = (first + tick) / perSecond
        }
        r.begun = index
        let posed = steps[...index].last { $0.pose != nil }
        let rest = passageRest ?? (man.pose, man.frame, man.facingRight, first)
        let facing = steps[...index].last { $0.facingRight != nil }?.facingRight ?? rest.facingRight
        if let posed, let pose = posed.pose { return (r, pose, posed.frame, facing) }
        // Only a pose he rests in is kept: nothing of what had him is drawn on a passage, and a walk's frame would
        // stand still, so he stands instead.
        if !Self.passageKeeps.contains(rest.pose) { return (r, .stand, 0, facing) }
        return (r, rest.pose, rest.frame, facing)
    }

    /// A step that holds the walker once it has begun: a hidden step, a lift or a ride.
    private static func holdsHim(_ step: ScriptStep?) -> Bool {
        step?.hidden == true || step?.lift != nil || step?.rides.isEmpty == false
    }

    /// The track a step has him ride in run `r`: of a list, the one the run's number picks (`Running.round`); nil for
    /// a step that rides none.
    private static func ride(of step: ScriptStep?, in r: Running) -> String? {
        guard let rides = step?.rides, !rides.isEmpty else { return nil }
        let n = rides.count
        return rides[((r.round % n) + n) % n]
    }

    /// The first of a step's carried things whose `when` holds now.
    private func chooseCarried(_ names: [String], world: WorldSnapshot, signals: SceneSignals) -> String? {
        let laid = tenthWaits ? laid : nil
        return names.first { name in
            doc.carried[name].map { $0.when?.holds(world: world, signals: signals, lit: lit, laid: laid) ?? true } ?? false
        }
    }

    /// The set-down place of the thing the running script carries (`Running.carriedTo`), chosen once a run, on the
    /// first update at or past the run's first step that carries the theme's things, by that step whatever step is in
    /// charge then: the thing it chooses as it begins, so the steps after it that name `ScriptStep.carriedPlace` go
    /// where that thing is set down, whatever is laid out by then.
    private mutating func chooseCarriedPlace(world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval) {
        guard var r = running, !r.carriedChosen, !r.steps.isEmpty, r.back == nil else { return }
        let first = r.steps.lazy.enumerated().compactMap { k, step -> (index: Int, names: [String])? in
            if case .things(let names)? = step.carry { return (k, names) }
            return nil
        }.first
        guard let first else {
            // A run with no step that carries the theme's things has nothing to choose, now or later.
            r.carriedChosen = true
            running = r
            return
        }
        guard Self.state(of: r, at: t).index >= first.index else { return }
        let names = first.names
        r.carriedChosen = true
        r.carriedThing = chooseCarried(names, world: world, signals: signals)
        r.carriedTo = r.carriedThing.flatMap { doc.carried[$0]?.setDown }
        running = r
    }

    /// What the step in charge of a running script wants of him.
    private mutating func scriptIntent(of r: Running, at t: TimeInterval) -> Intent {
        let step = Self.state(of: r, at: t).step
        // A step in the pose of the routine's key in charge that names no frame of its own keeps the key's, so
        // fishing in a script keeps the stance he fished in.
        var frame = step?.frame
        if frame == nil, let pose = step?.pose {
            let routine = routineIntent(at: t)
            if routine.pose == pose { frame = routine.frame }
        }
        // What he does of his own accord where he stands, he does facing as he stood: his wave and his yawn
        // the way his day has him face, his packing the way the grill did.
        let facing = step?.facingRight ?? (r.own != nil && stepPlace(step, of: r) == nil ? lastMan?.facingRight : nil)
        return Intent(
            place: stepPlace(step, of: r), run: r.alarm != nil, pose: step?.pose, frame: frame, facingRight: facing)
    }

    /// The place a step waits for him at: its own, or, for a ride, the first key's place of the track he rides; for
    /// a step that names `ScriptStep.carriedPlace`, where the thing the run carries is set down, or none.
    private func stepPlace(_ step: ScriptStep?, of r: Running) -> String? {
        if let place = step?.place { return place == ScriptStep.carriedPlace ? r.carriedTo : place }
        if let ride = Self.ride(of: step, in: r), let first = sortedTracks[ride]?.keys.first { return first.place }
        return nil
    }

    /// A ride step that has begun, with the ride's track and the time on it he has reached: from the first key's, where
    /// the step waited for him, up to the last key's, so a step longer than its track leaves him at the last key and
    /// never slides back toward the first.
    private func riding(
        at t: TimeInterval, waiting: Bool
    ) -> (index: Int, name: String, track: Track, clock: TimeInterval)? {
        guard let r = running, !waiting, walker?.arrived == true else { return nil }
        let s = Self.state(of: r, at: t)
        guard let ride = Self.ride(of: s.step, in: r), let track = sortedTracks[ride], track.keys.count > 1,
            let first = track.keys.first, let end = track.keys.last
        else { return nil }
        let began = r.beganTime[s.index] ?? (r.start + Self.offset(of: s.index, in: r))
        return (s.index, ride, track, min(first.t + max(0, t - began), end.t))
    }

    /// He rode at the last update and the same ride step has him now, over the ground or landing: its track has him
    /// at a height over 0 at this update's time, or had him at one at the last update. So the tick he lands on is
    /// still the ride's, placed at its landing key in its frame, and what lets the ride go acts from the update after.
    private func inTheAir(at t: TimeInterval) -> Bool {
        guard let was = riding, running?.name == was.script, let ride = riding(at: t, waiting: false),
            ride.index == was.index, let spot = rideSpot(ride.track, at: ride.clock)
        else { return false }
        return spot.lift > 0 || (lastMan?.lift ?? 0) > 0
    }

    /// Where a ride's track puts his feet at `clock` on the track's own time, from its first key's t: his left edge
    /// and his feet's row, as a place is, with his height in the air over it. A rigid track keeps its shape from its
    /// first key's place, and may have him out of the window.
    private func rideSpot(_ track: Track, at clock: TimeInterval) -> (x: Int, y: Int, lift: Int)? {
        track.placed(
            at: clock, clamped: { name in self.graph.point(name).map { ($0.x, $0.y) } },
            unclamped: { name in self.graph.unclampedPoint(name).map { ($0.x, $0.y) } })
    }

    /// The places of a ride's keys either side of `clock`: the last key reached and the next; at or past the last key,
    /// the last two. The keys are sorted by t; nil for a track of fewer than two, which no ride is.
    static func between(_ track: Track, at clock: TimeInterval) -> Between? {
        let keys = track.keys
        guard keys.count > 1 else { return nil }
        let reached = min(keys.lastIndex { $0.t <= clock } ?? 0, keys.count - 2)
        return Between(from: keys[reached].place, to: keys[reached + 1].place)
    }

    /// The ride's end: he is set down where he was last drawn, which is the track's last key when the ride ran its
    /// course, and off the graph when the alarm cut it short, from where the walker takes him back onto it. The spot
    /// is the track's at the time he was drawn at, on the graph as it is now, so a window that changed size since
    /// sets him down where the ride left him in the new one and never where that spot lay in the old. What he was
    /// aimed at is forgotten, as on a resize, so the next aim sends him there even when it is the ride's start.
    /// Where two places share the pixel he lands on, he stands at the one the ride's keys name.
    private mutating func landRide(_ track: Track, at clock: TimeInterval) {
        guard let spot = rideSpot(track, at: clock) else { return }
        var named: [String] = []
        for key in track.keys.reversed() where !named.contains(key.place) { named.append(key.place) }
        walker?.strand(atX: spot.x, feetRow: spot.y, preferring: named)
        aimed = nil
    }

    private static func duration(_ step: ScriptStep) -> TimeInterval {
        step.seconds.isFinite ? max(0, step.seconds) : 0
    }

    /// What a script's steps up to `last` show and hide, of `only` when it is given: since when each item shown has
    /// been shown, and where he was as the step that showed it began. A step begun at the script's update keeps the
    /// time it began (`Running.beganTime`); one past them, which only a script that plays out has, begins at its
    /// offset. A step played unseen shows and hides nothing.
    private static func played(_ r: Running, through last: Int, only: Set<String>? = nil) -> (
        shown: Set<String>, hidden: Set<String>, since: [String: TimeInterval], shownAt: [String: ManSpot]
    ) {
        var shown = Set<String>(), hidden = Set<String>()
        var since: [String: TimeInterval] = [:]
        var shownAt: [String: ManSpot] = [:]
        // Where a step began stays what it was when it began: a later step that waits for him moves the script's
        // start, and must not set back the clock of what an earlier step shows (Lighthouse's wave was set back at every
        // carve of his ride).
        var begin = r.start
        for (i, step) in r.steps[..<min(last + 1, r.steps.count)].enumerated() {
            if let began = r.beganTime[i] {
                begin = began
            } else if i > r.begun {
                begin = r.start + offset(of: i, in: r)
            }
            // An alarm's `held` step passed over by its end has its time taken out, not what it did: the lantern it
            // lit stays lit and what it put away stays away while he lets it go.
            if r.unseen.contains(i), !(r.alarm != nil && step.alarm == .held) {
                begin += duration(step)
                continue
            }
            let shows = only.map { o in step.show.filter(o.contains) } ?? step.show
            let hides = only.map { o in step.hide.filter(o.contains) } ?? step.hide
            shown.subtract(hides)
            hidden.subtract(shows)
            shown.formUnion(shows)
            hidden.formUnion(hides)
            for id in hides {
                since[id] = nil
                shownAt[id] = nil
            }
            // Shown again by a later step without a hide between, it has been shown all along.
            for id in shows where since[id] == nil {
                since[id] = begin
                shownAt[id] = r.beganAt[i]
            }
            begin += duration(step)
        }
        return (shown, hidden, since.filter { shown.contains($0.key) }, shownAt.filter { shown.contains($0.key) })
    }

    /// The script that has him is let go. One let go before its time is out, once it has begun, that shows or hides
    /// an item marked `playsOut` plays it out (`playingOut`), in place of any that played out before; what else it
    /// shows, what he holds, goes back at once.
    private mutating func letGo(at t: TimeInterval) {
        let marks = { (step: ScriptStep) in
            step.show.contains(where: self.playsOut.contains) || step.hide.contains(where: self.playsOut.contains)
        }
        // A catch the alarm defers is played again in full after it, so it does not also play out: its marked items
        // would be seen twice.
        let deferred = pendingCatch && running?.name == tenthScript
        // An alarm run's way back has already taken back what it showed: nothing of it plays out.
        if let r = running, r.begun >= 0, t - r.start < r.total, !deferred, r.back == nil,
            r.steps.contains(where: marks)
        {
            playingOut = r
        }
        running = nil
    }

    // MARK: A script set aside

    /// The alarm finds him with a thing of the theme's in his hands (`inHands`): the script that has him is set aside
    /// as it stands, not let go, so nothing of it plays out and no catch is deferred for it, and a trip stays the trip
    /// under way. He stops (`Walker.halt`), and what he was aimed at is forgotten, as at a ride's end, so the next aim
    /// is sent once the thing stands. Until then it counts as a script of the theme's that has him.
    private mutating func setAside(_ r: Running, index: Int, thing: String) {
        aside = Aside(
            run: r, index: index, thing: thing, stop: nil, facingRight: lastMan?.facingRight ?? true, phase: .stopping)
        running = nil
        walker?.halt()
        aimed = nil
        departure = nil
    }

    /// He stands still in sight: he sets the thing down on the stop where he stopped, on the graph as it is, from this
    /// update's tick; in a still scene it is down at once.
    private mutating func standItDown(on stop: Walker.Stop, facingRight: Bool, at t: TimeInterval, still: Bool) {
        aside?.stop = stop
        aside?.facingRight = facingRight
        aside?.phase = still ? .down : .settingDown(since: Self.tick(of: t) / Walker.ticksPerSecond)
    }

    /// The scene's tick `t` falls on, counted in whole ticks as the walker counts them (`passageView`).
    private static func tick(of t: TimeInterval) -> Double {
        (min(max(t * Walker.ticksPerSecond + 1e-9, 0), 1e15)).rounded(.down)
    }

    /// The ticks since he began to set the thing down, counted on the scene's tick grid from the update it began, so
    /// an update a little early or late shows the same pose; nil when he is not setting it down.
    private func setDownTick(at t: TimeInterval) -> Int? {
        guard case .settingDown(let since)? = aside?.phase else { return nil }
        return Int(max(0, Self.tick(of: t) - Self.tick(of: since)))
    }

    /// The set-down's ticks: a led thing's (`ledTicks`), or one in his arms' (`setDownTicks`).
    private func setDownLength(_ a: Aside) -> Int {
        if doc.carried[a.thing]?.held == .led { return Self.ledTicks }
        return Self.setDownTicks.hold + Self.setDownTicks.bend + Self.setDownTicks.rise
    }

    /// He sets the thing down where he stands, facing as he held it, `n` ticks in: `setDownTicks.hold` ticks in its
    /// held pose at its standing frame, the thing in his hands; then `bend` in `light`, as a step that names it shows
    /// it, the thing down from the first of them; then `rise` in `stand`. A led thing is down from the first tick, and
    /// he stands beside it. What it returns is the thing as he is drawn with it, nil once it is down.
    private func showSetDown(_ man: inout ManPlacement, _ a: Aside, tick n: Int, at t: TimeInterval) -> CarriedDraw? {
        guard !man.hidden, let thing = doc.carried[a.thing] else { return nil }
        let ticks = Self.setDownTicks, arms = thing.held == .arms
        if arms, n < ticks.hold {
            man.show(thing.held.pose, facingRight: a.facingRight, at: t, frame: ManHold.stand)
            return CarriedDraw(id: a.thing, held: thing.held)
        }
        man.show(arms && n < ticks.hold + ticks.bend ? .light : .stand, facingRight: a.facingRight, at: t)
        return nil
    }

    /// The thing on the ground as the window is now: his spot at its stop, which a resize moves with its edge; at
    /// the stop's first place should the graph no longer have the edge. Down from the set-down's bend, a led thing's
    /// from its first tick.
    private func setDown(_ a: Aside, at t: TimeInterval) -> SetDown? {
        let isDown = switch a.phase {
        case .down: true
        case .stopping, .settingDown: !stillInHands(a, at: t)
        case .pickingUp: (pickUpTick(at: t) ?? 0) < pickUp(a).inHands
        }
        guard isDown, let stop = a.stop, let p = graph.point(of: stop) ?? graph.point(stop.from) else {
            return nil
        }
        return SetDown(id: a.thing, x: p.x, feetRow: p.y, facingRight: a.facingRight)
    }

    /// Set aside, the thing is still in his hands: while he stops, and through the set-down's `hold` ticks.
    private func stillInHands(_ a: Aside, at t: TimeInterval) -> Bool {
        switch a.phase {
        case .stopping: true
        case .settingDown: doc.carried[a.thing]?.held == .arms && (setDownTick(at: t) ?? 0) < Self.setDownTicks.hold
        case .down, .pickingUp: false
        }
    }

    /// He stands at rest on the thing's stop: its pixel on the graph as it is.
    private func atTheStop(_ a: Aside) -> Bool {
        guard let stop = a.stop, let here = walker?.stop, let p = graph.point(of: stop), let q = graph.point(of: here)
        else { return false }
        return p == q
    }

    /// Where he goes to fetch the thing that stands: its stop, until he stands there.
    private func fetchAim(_ a: Aside) -> Aim? {
        guard a.phase == .down, let stop = a.stop, !atTheStop(a) else { return nil }
        return Aim(stop: stop)
    }

    /// He can fetch the thing: its stop lies on the graph as it is, and he is there, on his way or has a way to it.
    private func canFetch(_ a: Aside) -> Bool {
        guard let stop = a.stop, graph.point(of: stop) != nil, var way = walker else { return false }
        if a.phase != .down || aimed == Aim(stop: stop) || atTheStop(a) { return true }
        return way.go(to: stop, run: false)
    }

    /// The point an aim sends him to: a place's, or a stop's on the graph as it is.
    private func point(of aim: Aim) -> (x: Int, y: Int)? {
        if let stop = aim.stop { return graph.point(of: stop) }
        return graph.point(aim.place)
    }

    /// He stands at the thing's stop: he takes it up from this update's tick, turning first when he faces the other
    /// way from how he held it.
    private mutating func beginPickUp(facingRight: Bool, at t: TimeInterval) {
        guard let a = aside else { return }
        aside?.phase = .pickingUp(since: Self.tick(of: t) / Walker.ticksPerSecond, turns: facingRight != a.facingRight)
    }

    /// The ticks since he began to take the thing up, on the scene's tick grid as the set-down's are; nil when he is
    /// not taking it up.
    private func pickUpTick(at t: TimeInterval) -> Int? {
        guard case .pickingUp(let since, _)? = aside?.phase else { return nil }
        return Int(max(0, Self.tick(of: t) - Self.tick(of: since)))
    }

    /// The pick-up's ticks: those of its turn, the first with the thing in his hands, and all of them. The set-down
    /// backwards, after `Walker.turnTicks` when he turns first; a led thing's `ledTicks`, in his hand from the first.
    private func pickUp(_ a: Aside) -> (turn: Int, inHands: Int, length: Int) {
        guard case .pickingUp(_, let turns) = a.phase else { return (0, 0, 0) }
        let turn = turns ? Walker.turnTicks : 0
        guard doc.carried[a.thing]?.held == .arms else { return (turn, turn, turn + Self.ledTicks) }
        let ticks = Self.setDownTicks
        return (turn, turn + ticks.rise + ticks.bend, turn + ticks.rise + ticks.bend + ticks.hold)
    }

    /// He takes the thing up where it stands, `n` ticks in: turning first when he came back to it facing the other
    /// way, then the set-down backwards, facing as he held it: `rise` ticks in `stand` and `bend` in `light` with it
    /// still down, then `hold` in its held pose at its standing frame, the thing in his hands. A led thing is in his
    /// hand from the first of `ledTicks`, in `lead`'s standing frame. What it returns is the thing as he is drawn with
    /// it, nil while it is down.
    private func showPickUp(_ man: inout ManPlacement, _ a: Aside, tick n: Int, at t: TimeInterval) -> CarriedDraw? {
        guard !man.hidden, let thing = doc.carried[a.thing] else { return nil }
        let parts = pickUp(a)
        if n < parts.turn {
            man.show(.turn, facingRight: nil, at: t, frame: 0)
            return nil
        }
        if n < parts.inHands {
            man.show(n - parts.turn < Self.setDownTicks.rise ? .stand : .light, facingRight: a.facingRight, at: t)
            return nil
        }
        let frame = thing.held == .arms ? ManHold.stand : ManLead.stand
        man.show(thing.held.pose, facingRight: a.facingRight, at: t, frame: frame)
        return CarriedDraw(id: a.thing, held: thing.held)
    }

    /// The set-aside run has him again, pinned at the start of the step that carried, the thing chosen and in his
    /// hands where he stands: once he has taken it up, and at once when the alarm let him go with it still in his
    /// hands, in a still scene, or with no way to it. He faces as he held it once he has turned to take it up.
    private mutating func takeUpAside(at t: TimeInterval) {
        guard let a = aside else { return }
        if case .pickingUp = a.phase { walker?.face(right: a.facingRight) }
        var r = a.run
        r.waitingAt = nil
        Self.pin(&r, to: a.index, at: t)
        running = r
        carrying = (r.name, r.opened, a.index, a.thing, true)
        aside = nil
    }

    /// The scene seconds from a script's start to its step `index`.
    private static func offset(of index: Int, in r: Running) -> TimeInterval {
        r.steps[..<min(max(index, 0), r.steps.count)].reduce(0) { $0 + duration($1) }
    }

    /// A step that names a place begins once he stands there, arrived and in sight: until then it is held at its
    /// start, its seconds not running, and shows and hides nothing. So a catch is landed at his rod however far he
    /// had to walk to it, and the grill is lit only once he is at it. A place he cannot get to is not waited for, and
    /// nor is any while the scene stands still, when he cannot walk: the step plays where he stands and the script
    /// keeps its own clock, but a step at a place he is not at then shows and hides nothing (`Running.unseen`), so a
    /// still frame never shows a landing at an empty rod and the newest fish appears on the line as the script ends.
    /// The waiting step is pinned (`Running.waitingAt`). True while the step in charge waits.
    ///
    /// A hidden or a lift step names no place, but waits the same way until he is at rest wherever his last aim took
    /// him, so it never begins mid-walk and he never walks out of sight nor rises off a walk; once it has begun the
    /// walker is held (`update`). A ride waits for him at its track's first key's place, and holds the walker there
    /// once begun while his feet follow the track.
    private mutating func holdStepForHim(_ man: ManPlacement, atRest: Bool, at t: TimeInterval, still: Bool) -> Bool {
        guard var r = running else { return false }
        let s = Self.state(of: r, at: t)
        let place = stepPlace(s.step, of: r)
        // A ride waits for him at its track's first key, as a step at a place does; a hidden or a lift step wherever
        // he comes to rest.
        let atRestOnly = Self.holdsHim(s.step) && s.step?.rides.isEmpty != false
        let waits = place != nil || atRestOnly
        let there = atRestOnly ? atRest : man.place == place && !man.hidden
        let unreachable = !atRestOnly && aimed?.place == place && !aimReached
        // An alarm's script waits for him in a still scene too: its steps are what the alarm shows, and played unseen
        // they would light the lantern at an empty place.
        let unseen = still && r.alarm == nil
        // A step that has begun keeps what it showed and hid: a set-aside run taken up again in a still scene, away
        // from the place of the step that carried, plays it where he stands.
        if unseen, waits, !there, !unreachable, !r.unseen.contains(s.index), s.index > r.begun {
            r.unseen.insert(s.index)
            running = r
        }
        guard waits, !there, !unreachable, !unseen else {
            if r.waitingAt != nil {
                r.waitingAt = nil
                running = r
            }
            return false
        }
        r.waitingAt = s.index
        Self.pin(&r, to: s.index, at: t)
        running = r
        return true
    }

    /// The script's start moved so that step `index` is in charge from its start at `t`: a hair past it, so the step
    /// in charge is this one whatever the rounding.
    private static func pin(_ r: inout Running, to index: Int, at t: TimeInterval) {
        r.start = t - offset(of: index, in: r) - 1e-9
    }

    private func script(_ name: String, startedAt start: TimeInterval, keyed: Bool = false) -> Running? {
        guard let s = doc.scripts[name], !s.steps.isEmpty else { return nil }
        return Running(
            name: name, keyed: keyed, waits: s.waits, steps: s.steps, start: start, opened: start,
            total: s.steps.reduce(0) { $0 + Self.duration($1) })
    }

    /// The run of the alarm's script for `waiting` (`SceneDoc.alarmScript`), nil when the theme gives none or it is
    /// not marked. Its `total` is a round, the seconds before its `back` step: a round that is out starts over or, once
    /// the wait is over, ends, so the way back is played only by an end and never by the clock.
    private func alarmRun(_ waiting: SceneSignals.Waiting, startedAt start: TimeInterval) -> Running? {
        guard let name = doc.alarmScript(waiting), let s = doc.scripts[name], let marks = s.alarmMarks else {
            return nil
        }
        return Running(
            name: name, steps: s.steps, start: start, opened: start,
            total: s.steps[..<marks.back].reduce(0) { $0 + Self.duration($1) }, alarm: waiting)
    }

    /// How fast an alarm run's way back plays: the whole of its steps before `lit` in its `back` step's seconds.
    /// Infinite for a way back of no seconds, which is over as it begins.
    private func backRate(of r: Running) -> Double {
        guard let marks = doc.scripts[r.name]?.alarmMarks else { return .infinity }
        let before = r.steps[..<marks.lit].reduce(0) { $0 + Self.duration($1) }
        let seconds = Self.duration(r.steps[marks.back])
        return seconds > 0 ? before / seconds : .infinity
    }

    /// The age at `t` of a thing an alarm run on its way back shows, nil for one it does not.
    private func backAge(of id: String, in r: Running, at t: TimeInterval) -> TimeInterval? {
        guard let back = r.back, let age = back.ages[id] else { return nil }
        let rate = backRate(of: r)
        return rate.isFinite ? age - rate * (t - back.from) : 0
    }

    /// In this order: the alarm and a script's end; the grill; the catch, which cuts in on a script a routine key
    /// started; the deferred catch; the schedules' events, which cut in on such a script too; a routine key's own
    /// script; and last, after everything of the theme's, one of cozydev's own (`startOwnScript`). What a script
    /// shows and hides is read from `running`, so one that is cut in on puts its items back by itself, but for the
    /// items marked `playsOut`, which play out its clock: whatever lets a script go early goes through `letGo`.
    ///
    /// One of cozydev's own is a running script as a routine key's is (`keyed`), so the alarm drops it, a compaction
    /// replaces it, and a catch and a scheduled event cut in on it, here as for a key's script. Two cuts are its
    /// alone: the storm and his sleep end it (`endsOwn`), and a routine key's script starts over it.
    ///
    /// In a theme with no scene of its own for a compaction (`packsThrough`) the compaction is his packing's: it
    /// ends his tea as a theme's grill would, the packing's steps start over while its time lasts, and the packing
    /// ends with its time (`packs`).
    private mutating func updateScripts(
        world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval, alarmActive: Bool, asked: TimeInterval,
        still: Bool, everyday: Bool, canReturn: Bool, wentBack: Bool
    ) {
        let date = world.date
        if !tenthWaits { laid = signals.contextTenths ?? 0 }
        // A scene clock gone back past an alarm run's start drops it: its steps and its end are timed on that clock.
        // One for the alarm as it is starts on this update (below).
        if wentBack, let r = running, r.alarm != nil, t < r.opened { running = nil }
        // So does it drop a set-aside run, and the thing with it.
        if wentBack, let a = aside, t < a.run.opened { aside = nil }
        // A pick-up that is over has the set-aside run go on. The alarm, come again while he takes it up, finds the
        // thing in his hands, the run has him again at once and is set aside below from where he stands; or it finds
        // the thing still on the ground, and it stands on.
        if let a = aside, let n = pickUpTick(at: t) {
            if n >= pickUp(a).length || alarmActive && n >= pickUp(a).inHands {
                takeUpAside(at: t)
                // The thing is in his hands from this update on, so the alarm on this very update sets the run aside
                // again rather than letting it go (`inHands` is otherwise the last update's).
                if alarmActive { inHands = a.thing }
            } else if alarmActive {
                aside?.phase = .down
            }
        }
        // An alarm run ends on the update the wait is over (a beckon is that too) or turns to another, and plays its
        // end before a run for what the alarm is then has him.
        if var r = running, let wait = r.alarm, !r.ending, !alarmActive || signals.waiting != wait {
            if r.begun < 0 {
                // He is not there yet: nothing of it was shown, so there is nothing to end.
                running = nil
            } else {
                r.ending = true
                if let lit = doc.scripts[r.name]?.alarmMarks?.lit, r.begun < lit {
                    // Not yet lit: what it shows goes back the way it came, from how old each thing is now.
                    let since = Self.played(r, through: r.begun).since
                    r.back = (t, since.mapValues { t - $0 })
                }
                running = r
            }
        }
        // The alarm's script for the wait starts as the alarm begins, or as the wait turns to one that has a script.
        let alarmStarts = alarmActive && running?.alarm == nil ? alarmRun(signals.waiting, startedAt: t) : nil
        // The alarm ends a catch or a theme's script: its items go back to how they were before it began, but for
        // those it plays out (`letGo`), and no step plays at the lantern. A catch it ended (the tenth's script, `SceneDoc.tenthScript`) is deferred (below); a
        // theme's other script is dropped. The grill is not ended: it follows the compaction, the alarm or not. An
        // alarm's script is alone in `running`, so it lets the grill go too; the grill is then owed, and plays from
        // its first step once he is free. A script of the theme's with a thing of the theme's in his hands is set aside
        // instead (`setAside`).
        if alarmActive, let r = running, r.alarm == nil, r.name != "grill" || alarmStarts != nil {
            if let thing = inHands, r.name != "grill", r.own == nil, let c = carrying, c.script == r.name,
                c.opened == r.opened
            {
                setAside(r, index: c.index, thing: thing)
            } else {
                if r.name == tenthScript, !tenthWaits { pendingCatch = true }
                if r.name == "grill" { grillOwed = true }
                letGo(at: t)
            }
        }
        if let run = alarmStarts { running = run }
        // The storm and his sleep end one of cozydev's own at once, so the routine has him on this update: he is
        // never shown sitting at his watch or in his hammock. They end no script of the theme's.
        if running?.own != nil, Self.endsOwn(world) { letGo(at: t) }
        // Where the compaction is his packing's: it takes him from his tea, and his packing is over with its time.
        let packs = packsThrough && Self.packs(signals, at: date)
        if packsThrough, running?.own == .tea, Self.isCompacting(signals) { letGo(at: t) }
        if packsThrough, running?.own == .pack, !packs { letGo(at: t) }
        // A step that waited for him at the last update still waits now, however long the updates paused.
        if var r = running, let index = r.waitingAt {
            Self.pin(&r, to: index, at: t)
            running = r
        }
        // The sending's steps before its mark hold until the lead is out, counted from the update its swarm was first
        // seen on with the slack of the ticks' sum, as the gesture's own chance has it: on the first update after it
        // the marked step is in charge, however the steps' seconds and the ticks' sum fell.
        if var r = running, let mark = r.sendMark, let due = r.sendDue, t >= due - 1e-6 {
            r.sendDue = nil
            if Self.state(of: r, at: t).index <= mark { Self.pin(&r, to: mark, at: t) }
            running = r
        }
        // So does an alarm's `held` step pinned at the last update, where it stood.
        if var r = running, let at = r.heldAt {
            r.start = t - at
            running = r
        }
        // An alarm run's end. After the lighting it plays on to its way back, passing over its `held` step unseen on
        // the update it would have him, so the step after it begins then; before the lighting its way back runs until
        // the oldest thing it shows is back at its first frame. When the end is over he is let go, and a run for
        // the alarm as it is then starts at once, from its first step.
        if var r = running, r.ending {
            if r.back == nil, let held = doc.scripts[r.name]?.alarmMarks?.held, !r.unseen.contains(held) {
                let index = Self.state(of: r, at: t).index
                if r.begun < held, index >= held {
                    // A pause in the updates carried it past the start of a `held` step no update saw: none of it
                    // counts, so the steps after it run from where it would have begun.
                    r.unseen.insert(held)
                    r.heldAt = nil
                    r.start -= Self.duration(r.steps[held])
                    running = r
                } else if index == held {
                    r.unseen.insert(held)
                    r.heldAt = nil
                    Self.pin(&r, to: held + 1, at: t)
                    running = r
                }
            }
            let over = r.back != nil
                ? r.back!.ages.keys.allSatisfy { (backAge(of: $0, in: r, at: t) ?? 0) <= 0 }
                : t - r.start >= r.total
            if over {
                letGo(at: t)
                if alarmActive { running = alarmRun(signals.waiting, startedAt: t) }
            }
        }
        // Once the alarm is over and nothing else has him, a set-aside run has him again at once while the thing is
        // still in his hands, in a still scene, where it goes on unseen on its clock, and when he has no way to the
        // thing; else he fetches it first (`update`).
        if let a = aside, !alarmActive, running == nil, still || stillInHands(a, at: t) || !canFetch(a) {
            takeUpAside(at: t)
        }
        // A script that has run its steps ends, except the grill, which holds its last step, and the packing of a
        // theme without a grill, whose steps start over while its time lasts and the scene is in everyday motion.
        // An alarm's round that is out starts over while its wait lasts: at this update's time, however long the
        // updates paused, so a long pause plays one round from its start and nothing of the rounds it passed over.
        if let r = running, r.name != "grill", !r.ending, t - r.start >= r.total {
            if let wait = r.alarm {
                var round = alarmRun(wait, startedAt: t)
                round?.colour = r.colour
                running = round
            } else {
                // A new round is a start, and nothing of his own starts without everyday motion.
                running = r.own == .pack && packs && everyday ? ownScript(.pack, startedAt: t) : nil
            }
        }
        // An alarm's `held` step holds while the wait no longer loops (done's, and a question's from
        // `Director.sweep`): pinned where it stands, its seconds do not run, so he holds the lantern until the wait
        // is seen to.
        if var r = running, let wait = r.alarm, !r.ending, let held = doc.scripts[r.name]?.alarmMarks?.held {
            let loops = wait == .asking && asked < Self.sweep
            if !loops, Self.state(of: r, at: t).index == held {
                if r.heldAt == nil { r.heldAt = t - r.start }
            } else {
                r.heldAt = nil
            }
            running = r
        }

        // The grill. A compaction never takes him from a script of the theme's: the grill is owed, and starts from
        // its first step on the update he is free, so its train comes in from the edge rather than appearing mid-way.
        // Over nothing or one of cozydev's own it starts at once, in step with the compaction, or on its last step
        // if only the embers are left. It is let go only when its steps have gone and the compaction and its embers
        // are over; while they last its last step is held.
        let compacting = Self.isCompacting(signals)
        let embers = signals.compactedAt.map { done in
            let age = date.timeIntervalSince(done)
            return age >= 0 && age < Self.emberSeconds
        } ?? false
        if running?.name != "grill", compacting || embers || grillOwed,
            doc.scripts["grill"]?.steps.isEmpty == false
        {
            // A set-aside script has him as one under way does.
            if aside != nil || running.map({ $0.own == nil }) == true {
                grillOwed = true
            } else if var r = script("grill", startedAt: t) {
                if !grillOwed {
                    let age = compacting ? signals.compactingSince.map { date.timeIntervalSince($0) } : nil
                    let past = max(0, age ?? r.total)
                    r.start = t - min(past, 1e6)
                    r.pastItsSteps = past >= r.total
                }
                grillOwed = false
                letGo(at: t)
                running = r
            }
        } else if let grill = running, grill.name == "grill", !compacting, !embers,
            grill.pastItsSteps || t - grill.start >= grill.total
        {
            // A grill that played its steps had its train take what was laid out: nothing stands, and every tenth
            // the context has after it is a trip owed, so none of them appears on an empty deck without him carrying
            // it out. One started past its steps (the embers alone) took nothing, and what is laid falls with the
            // context as it would without it. He packs where the grill left him, if it had him and he can now, and
            // no trip is owed: with a trip owed the trip has him instead. A grill whose step still waited for him (he
            // looked toward its place, walked there, or the alarm had him) left him nowhere.
            if tenthWaits {
                if grill.pastItsSteps {
                    fallWithContext(signals.contextTenths ?? 0, at: t)
                } else {
                    laid = 0
                    tripsOwed = signals.contextTenths ?? 0
                }
            }
            running = grill.waitingAt == nil
                ? packAfterGrill(world: world, at: t, alarmActive: alarmActive, everyday: everyday) : nil
        }

        // A new tenth: the catch, the script the theme names for a tenth (`SceneDoc.tenthScript`), or nothing in a theme with
        // neither. While the alarm has him it waits (the latest one only); while the grill runs or is owed, or a
        // theme's scheduled script runs, it is dropped, so a catch never starts over ahead of the grill it owes. It
        // cuts in on a script a routine key started (his cast, bite or reel): the fish on his line come from the
        // catch alone. Only the alarm takes him from a thing of the theme's in his hands: with one there, the catch
        // that would cut in on him, or start over, waits as it does for the alarm.
        if tenthWaits {
            oweTrips(signals: signals, date: date, at: t, alarmActive: alarmActive)
        } else if let tenth = signals.lastTenthAt, tenth != seenTenth, let tenthName = tenthScript {
            seenTenth = tenth
            let age = max(0, date.timeIntervalSince(tenth))
            // An alarm's script that plays its end still has him, the wait over or not, and so does a set-aside one.
            // So does the sending's script: the catch waits until it has set him back to his fishing, and then plays
            // whole, as it does after the alarm.
            if alarmActive || running?.alarm != nil || aside != nil || running?.sendMark != nil {
                pendingCatch = true
            } else if !grillOwed, running == nil || running?.name == tenthName || running?.keyed == true,
                let r = script(tenthName, startedAt: t - age), age < r.total
            {
                if running != nil, inHands != nil {
                    pendingCatch = true
                } else {
                    letGo(at: t)
                    running = r
                    pendingCatch = false
                }
            }
        }
        // The deferred catch plays in full once the alarm is over and he is back at rest at his routine place.
        if pendingCatch, !alarmActive, running == nil, aside == nil, settled {
            pendingCatch = false
            running = tenthScript.flatMap { script($0, startedAt: t) }
        }

        // A theme's own scripts start when an event of one of their schedules begins. The man's own activities (his
        // surf, schedules marked `activity`) start only in his day, as solar-clawd's surf does (surf.ts:38-40): never
        // while he sleeps, in the dark or in a storm, nor while Claude waits (the alarm drops every theme script). An
        // activity's event that begins then is seen and passed by. A theme's event (the UFO) comes whatever he is
        // doing and takes him where he is, cutting in on a script a routine key started; one that begins while
        // another of the theme's has him is passed by. A script that waits cuts in on neither: its event is
        // remembered (the latest only) and it starts once he is free, where the event's clock stands then, unless its
        // event is over or the script is past its end by then. Over one of cozydev's own every one of them starts at once.
        //
        // Scripts that name the same schedule take turns by the event's slot: of all the scripts that name it, sorted
        // by name, the one at the slot's number round their count, so Lighthouse's gusts come in their variants in turn
        // whichever band's schedule brings them.
        let off = StateCondition(all: ["asleep"]).holds(world: world, signals: signals, lit: lit)
            || StateCondition(all: ["dark"]).holds(world: world, signals: signals, lit: lit)
            || StateCondition(all: ["storm"]).holds(world: world, signals: signals, lit: lit)
        // The alarm drops a waiting script as it drops one under way.
        if alarmActive { pendingEvent = nil }
        var now = Set<String>()
        for e in world.events {
            let key = "\(e.kind)#\(e.seed)#\(e.slot)"
            now.insert(key)
            guard !seenEvents.contains(key), !alarmActive else { continue }
            if off, doc.schedules.contains(where: { $0.kind == e.kind && $0.activity }) { continue }
            // The turn is chosen among all the schedule's scripts, so how old the event is when it is first seen never
            // changes which variant it is; one already past its end then plays nothing.
            let turns: [String] = doc.scripts.keys.sorted().filter { name in
                guard let s = doc.scripts[name] else { return false }
                return !SceneScript.signalled.contains(name) && s.schedules.contains(e.kind)
            }
            guard !turns.isEmpty else { continue }
            let n = turns.count
            let eventStart = t - max(0, e.age)
            guard var r = script(turns[((e.slot % n) + n) % n], startedAt: eventStart), e.age < r.total
            else { continue }
            // Its own number, the slot's turn among the schedule's scripts, picks among a ride step's tracks: rounded
            // down, so a slot before the epoch counts on as one after it.
            r.round = e.slot / n - (e.slot % n < 0 ? 1 : 0)
            if aside == nil, running == nil || running?.own != nil {
                letGo(at: t)
                running = r
            } else if r.waits || inHands != nil && running?.keyed == true || aside?.run.keyed == true {
                // A script that would cut in on a key's script waits, as if it had `waits`, while he carries a thing
                // or it stands where he set it down.
                pendingEvent = (r.name, key, eventStart, r.round)
            } else if aside == nil, running?.keyed == true {
                letGo(at: t)
                running = r
            }
        }
        seenEvents = now
        if let pending = pendingEvent, !alarmActive, aside == nil, running == nil || running?.own != nil {
            pendingEvent = nil
            // An activity's event waited for is still passed by if he has since gone to sleep, into the dark or a
            // storm, as one first seen then is.
            let activity = doc.schedules.contains { $0.activity && pending.event.hasPrefix($0.kind + "#") }
            if now.contains(pending.event), !(off && activity),
                var r = script(pending.name, startedAt: pending.eventStart), t - pending.eventStart < r.total
            {
                // A round that had to wait is still its slot's.
                r.round = pending.round
                letGo(at: t)
                running = r
            }
        }

        startKeyScript(at: t, alarmActive: alarmActive, still: still)
        startOwnScript(
            world: world, signals: signals, at: t, alarmActive: alarmActive, everyday: everyday, canReturn: canReturn)
    }

    /// A waiting tenth's script (`tenthWaits`) carries the tenths out one thing a trip. A fresh tenth (a new one,
    /// younger than the script) owes a trip for the newest thing and, when no trip is owed, lays out at once what lies
    /// under it; while trips are owed it lays nothing out and every new tenth is a trip of its own after them. A rise
    /// of the context with no fresh tenth (a new tab, a tenth seen too late) is laid out at once. After a grill that
    /// played its steps nothing is laid and every tenth left is a trip owed (`updateScripts`). What
    /// is laid out falls with the context at once, and no more trips are owed than the context has tenths not laid
    /// out: a trip under way whose thing is no longer needed ends. While the grill is owed or runs none of that
    /// falls: the things stand until its train has taken them. A trip starts from its first step when he is free:
    /// at rest at his routine place with no script, in one of cozydev's own, or on the update a script or the alarm
    /// let him go (`held`), from where it left him, so he never goes back to his routine between two trips; never
    /// over another script, which it waits out, nor under the alarm, which ends it before its set-down and leaves it
    /// owed. Each trip lays out one thing as it sets it down (`update`).
    private mutating func oweTrips(signals: SceneSignals, date: Date, at t: TimeInterval, alarmActive: Bool) {
        let context = signals.contextTenths ?? 0
        var fresh = false
        if let tenth = signals.lastTenthAt, tenth != seenTenth {
            seenTenth = tenth
            let age = max(0, date.timeIntervalSince(tenth))
            fresh = tenthScript.flatMap { script($0, startedAt: t) }.map { age < $0.total } ?? false
        }
        if fresh, tripsOwed > 0 {
            // Things are still to be carried: laying any out now would stand one he has not yet set down (or has in
            // his arms) on the deck, so every new tenth is a trip of its own after them.
            tripsOwed = max(tripsOwed, context - laid)
        } else if fresh {
            laid = max(laid, context - 1)
            tripsOwed += 1
        } else if context > lastContext ?? -1 {
            laid = context
        }
        lastContext = context
        // While the grill is owed or runs what is laid stays for the train that takes it, and so does a trip under
        // way: they fall with the context once it is let go.
        if !grillOwed, running?.name != "grill" { fallWithContext(context, at: t) }
        if tripsOwed > 0, !alarmActive, aside == nil, running?.own != nil || running == nil && (settled || held),
            var r = tenthScript.flatMap({ script($0, startedAt: t) })
        {
            r.trip = true
            letGo(at: t)
            running = r
        }
    }

    /// What is laid out falls to the context's tenths, no more trips are owed than it has tenths not laid out, and a
    /// trip under way whose thing is no longer needed ends, one set aside with the thing it set down.
    private mutating func fallWithContext(_ context: Int, at t: TimeInterval) {
        laid = min(laid, context)
        tripsOwed = min(tripsOwed, max(0, context - laid))
        if running?.trip == true, tripsOwed == 0 { letGo(at: t) }
        if aside?.run.trip == true, tripsOwed == 0 { aside = nil }
    }

    // MARK: cozydev's own scripts

    /// The name one of cozydev's own runs under, which no script of a theme's is looked up by.
    private static func name(of own: OwnScript) -> String { "cozydev:\(own.rawValue)" }

    /// What ends one of cozydev's own that is under way, and keeps one from starting, besides what ends a routine
    /// key's script: the storm and his sleep.
    private static func endsOwn(_ world: WorldSnapshot) -> Bool { world.storm || world.activity == .sleep }

    /// The start rule all of cozydev's own share: only in everyday motion (so never in a still scene, the saver
    /// modes or with Reduce Motion), with no alarm, no script running and no catch waiting, and only when he stood
    /// calmly in his day at the end of the last update: at rest at his routine's place (`settled`), awake and out
    /// of the storm, in one of the `calm` poses, in sight and on the ground; and never while he has the mug of the tea
    /// at a railing in his hand (`mugInHand`).
    private func ownMayStart(world: WorldSnapshot, alarmActive: Bool, everyday: Bool) -> Bool {
        guard everyday, !alarmActive, running == nil, aside == nil, !pendingCatch, tripsOwed == 0, settled, !mugInHand,
            !Self.endsOwn(world),
            let man = lastMan
        else { return false }
        return Self.calm.contains(man.pose) && !man.hidden && man.lift == 0
    }

    /// Whether he packs now in a theme with no scene of its own for a compaction: from the compaction's start until
    /// `OwnScripts.packAfter` past its end.
    private static func packs(_ signals: SceneSignals, at date: Date) -> Bool {
        if isCompacting(signals) { return true }
        guard let done = signals.compactedAt else { return false }
        let age = date.timeIntervalSince(done)
        return age >= 0 && age < OwnScripts.packAfter
    }

    /// The packing after a theme's grill, on the update the grill ends, when the grill had him (its step no longer
    /// waited for him, which `updateScripts` asks): he packs where it left him when he is at rest there, in sight and on the ground, awake and out of the storm, in everyday motion, with no alarm and no
    /// catch waiting. That is all: not the start rule, since he stands in `grill` and has no routine place then.
    /// When he cannot there is no packing; it never waits.
    private func packAfterGrill(world: WorldSnapshot, at t: TimeInterval, alarmActive: Bool, everyday: Bool) -> Running? {
        guard everyday, !alarmActive, !pendingCatch, tripsOwed == 0, !Self.endsOwn(world), walker?.arrived == true,
            descent == nil,
            let man = lastMan, !man.hidden, man.lift == 0
        else { return nil }
        return ownScript(.pack, startedAt: t)
    }

    /// Whether a moment he was asked for one of his own at (a welcome, a yawn) is still to be answered: it is not
    /// the one seen last, and it came at most `OwnScripts.wait` ago by the world's clock. One that is older, or
    /// that finds him asleep, is seen there and then and never plays. A moment after the world's date has not
    /// happened yet.
    ///
    /// On an update without everyday motion (a still scene, the saver modes, Reduce Motion) a yawn asked for is
    /// seen and gone too (`lostWhenStill`), as a night's yawn that comes due then is. A welcome is not: it
    /// is asked for as you come back to the Mac, where the scene has stood still and moves a moment later, so it
    /// waits out its ten seconds like any welcome he cannot start.
    private static func asked(
        _ moment: Date?, seen: inout Date?, lostWhenStill: Bool, world: WorldSnapshot, everyday: Bool
    ) -> Bool {
        guard let moment, moment != seen else { return false }
        let age = world.date.timeIntervalSince(moment)
        guard age >= 0 else { return false }
        guard world.activity != .sleep, age <= OwnScripts.wait, everyday || !lostWhenStill else {
            seen = moment
            return false
        }
        return everyday
    }

    /// Starts the one of cozydev's own that is due, when the start rule lets one start: one at a time, the first in
    /// `OwnScript`'s order, the welcome, the packing, the conjuring, the tea break, the yawn. Called last, so everything of the
    /// theme's that begins on this update has begun. One that is due and does not start stays due for as long as
    /// its own rule says, so the next in the order follows it when it is over.
    ///
    /// The welcome is due for `OwnScripts.wait` from the moment it was asked for (`asked`), through a scene that
    /// stands still too.
    ///
    /// The packing is due, in a theme with no scene of its own for a compaction, while `packs` holds.
    ///
    /// The conjuring is due while commits wait for him (`tendGarden`), in a theme that can conjure and a scene
    /// whose everyday motion can come back (`canReturn`): he has not set off within
    /// `OwnScripts.conjureEvery` (`GardenTally.wantsHim`) and the wait has not lasted its two minutes
    /// (`waitedOut`), past which they come up of themselves. His ten minutes count from this start, however the
    /// conjuring ends. Without everyday motion it stays due while its two minutes last.
    ///
    /// The tea break is due while the selected tab's agent is in a slot of its unbroken work (`OwnScripts.teaSlot`)
    /// that has not been taken. A slot he cannot start in, whatever keeps him, passes with its grace, and one begun
    /// is taken however it ends. Once begun the pause no longer reads the work.
    ///
    /// The yawn is due for `OwnScripts.wait` from the moment one was asked for, whatever the hour, and from each
    /// yawn of a late night (`OwnScripts.yawnDue`) while `world.lateNight` holds and you typed in cozydev within
    /// `OwnScripts.typedWithin`. One begun is taken.
    ///
    /// A night's yawn that is due without everyday motion (a still scene, the saver modes, Reduce Motion) is taken
    /// there and then, as a yawn asked for is: it came due while the scene stood still and is gone, and he does not
    /// yawn for it when the scene moves again. The welcome waits (`asked`), and so does the tea break: an update
    /// without everyday motion leaves its slot open, so a break that is due may start any time in its two minutes,
    /// as soon as he stands calmly in everyday motion. The slot's own window (`OwnScripts.teaSlot`, `teaGrace`) is
    /// what ends it.
    private mutating func startOwnScript(
        world: WorldSnapshot, signals: SceneSignals, at t: TimeInterval, alarmActive: Bool, everyday: Bool,
        canReturn: Bool
    ) {
        let date = world.date
        let welcome = Self.asked(
            signals.welcomeAt, seen: &seenWelcome, lostWhenStill: false, world: world, everyday: everyday)
        let yawnAsked = Self.asked(
            signals.yawnAt, seen: &seenYawn, lostWhenStill: true, world: world, everyday: everyday)
        var tea: (since: Date, slot: Int)?
        if let since = signals.workingSince,
            let slot = OwnScripts.teaSlot(worked: date.timeIntervalSince(since)),
            !(teaTaken.map { $0.since == since && $0.slot == slot } ?? false)
        {
            tea = (since, slot)
        }
        var yawn: Int?
        if world.lateNight, let typed = signals.typedAt,
            (0...OwnScripts.typedWithin).contains(date.timeIntervalSince(typed)),
            let n = OwnScripts.yawnDue(at: t, seed: seed), n != yawnTaken
        {
            yawn = n
        }
        if !everyday, let yawn { yawnTaken = yawn }
        guard ownMayStart(world: world, alarmActive: alarmActive, everyday: everyday) else { return }
        if welcome, let r = ownScript(.welcome, startedAt: t) {
            seenWelcome = signals.welcomeAt
            running = r
        } else if packsThrough, Self.packs(signals, at: date), let r = ownScript(.pack, startedAt: t) {
            running = r
        } else if canReturn, tally.wantsHim(at: date), !tally.waitedOut(at: date),
            let r = ownScript(.conjure, startedAt: t)
        {
            tally.setOff(at: date)
            running = r
        } else if let tea, let r = ownScript(.tea, startedAt: t) {
            teaTaken = tea
            running = r
        } else if yawnAsked || yawn != nil, let r = ownScript(.yawn, startedAt: t) {
            if yawnAsked { seenYawn = signals.yawnAt }
            if let yawn { yawnTaken = yawn }
            running = r
        }
    }

    /// One of cozydev's own as a running script, from `OwnScripts`' steps: the tea at the theme's tea place when
    /// his graph has it, and the conjuring at the place he conjures at, facing the garden. Nil for the conjuring
    /// in a theme that cannot conjure.
    private func ownScript(_ own: OwnScript, startedAt start: TimeInterval) -> Running? {
        let tea = doc.spots?.tea.flatMap { graph.point($0) != nil ? $0 : nil }
        // He pours at the table, so without the tea place on his graph he sits where he stands, as without a rail;
        // a rail spot his graph cannot place is left out, as the tea place would be.
        let rail = own == .tea && tea != nil ? (doc.spots?.rail ?? []).filter { graph.point($0.place) != nil } : []
        var steps = OwnScripts.steps(
            own, teaPlace: tea, conjurePlace: conjureSpot?.place, rail: rail, teaFacingRight: doc.spots?.teaFacingRight)
        if own == .conjure, let facing = conjureSpot?.facingRight {
            for i in steps.indices { steps[i].facingRight = facing }
        }
        guard !steps.isEmpty else { return nil }
        return Running(
            name: Self.name(of: own), keyed: true, own: own, steps: steps, start: start, opened: start,
            total: steps.reduce(0) { $0 + Self.duration($1) })
    }

    // MARK: A routine key's script

    /// A key of the routine's track in charge that names a script starts it, once a loop, when he stands at the key's
    /// place, arrived and in sight, within `keyScriptGrace` of the key's time: never while another script runs, a
    /// catch waits, the alarm has him or the scene stands still, and never later than that, so he never casts long
    /// after the moment or out of turn. Where he stands is where the last update left him. One of cozydev's own
    /// under way there is no other script to it: the key's script starts over it, and never waits for it.
    private mutating func startKeyScript(at t: TimeInterval, alarmActive: Bool, still: Bool) {
        guard running == nil || running?.own != nil, aside == nil, !pendingCatch, tripsOwed == 0, !alarmActive, !still,
            let i = current,
            let name = doc.routine[i].track, let track = sortedTracks[name], !track.keys.isEmpty
        else { return }
        let active = activeKey(name: name, track: track, at: t)
        let key = track.keys[active.index]
        guard let scriptName = key.script, active.phase >= key.t, active.phase - key.t <= Self.keyScriptGrace else {
            return
        }
        let turn = KeyTurn(track: name, index: active.index, loop: active.loop)
        guard turn != keyTurn, walker?.arrived == true, let man = lastMan, man.place == key.place, !man.hidden,
            man.lift == 0
        else { return }
        guard let r = script(scriptName, startedAt: t, keyed: true) else { return }
        keyTurn = turn
        letGo(at: t)
        running = r
    }

    // MARK: His moments and his gaze

    /// Whether a moment may play over him as he is now: at rest, in sight, awake, over a pose it is drawn for. The
    /// cap's settle starts only where a run ends and plays there before whatever pose he arrives in takes over, the
    /// lantern's too (ruling R11), so its pose is the run's end, whatever the place's pose.
    private static func canPlay(_ m: ManMoment, over man: ManPlacement, atRest: Bool, world: WorldSnapshot) -> Bool {
        atRest && !man.hidden && world.activity != .sleep && (m == .settle || m.basePoses.contains(man.pose))
    }

    /// A swarm gone, or turned still, before the sending's marked step takes its gesture with it, as it does the
    /// gesture's own chance: the script plays on, so that he takes his things back, but he lifts his cap for nothing.
    private mutating func forgoSending() {
        if var r = running, r.sendMark != nil, !r.sent {
            r.sent = true
            running = r
        }
    }

    /// A run of the theme's script for the sending (`SceneDoc.send`), started at `t` where a new swarm finds him: only
    /// when he stands at rest and in sight at the script's place with nothing else having him (no script, no thing set
    /// aside, no set-off, no lift). A swarm comes with a beckon, so the alarm is not active then. The steps before its
    /// mark end with the lead: a shorter set holds on its last step until then (`updateScripts` pins the mark on the
    /// update the lead is out). It is a script of the theme's like any other, and no key's.
    private func sendRun(over man: ManPlacement, atRest: Bool, at t: TimeInterval) -> Running? {
        guard let name = doc.send, let s = doc.scripts[name], let mark = s.sendMark, running == nil, aside == nil,
            departure == nil, atRest, !man.hidden, man.lift == 0, let place = s.steps.first?.place, man.place == place,
            var r = script(name, startedAt: t)
        else { return nil }
        let before = r.steps[..<mark].reduce(0) { $0 + Self.duration($1) }
        r.steps[mark - 1].seconds += max(0, LightTimeline.leadSeconds - before)
        r.total = r.steps.reduce(0) { $0 + Self.duration($1) }
        r.sendMark = mark
        r.sendDue = t + LightTimeline.leadSeconds
        return r
    }

    /// The set-off to a new aim, held back in everyday motion while he stands at rest somewhere else and in sight: he
    /// looks toward it for `lookAheadSeconds`, or greets you for the greeting's length first when you just came to
    /// the tab and the greeting may play over what he stands in. Nil when he sets off at once.
    private func departing(
        to aim: Aim, greeted: Bool, everyday: Bool, world: WorldSnapshot, at t: TimeInterval
    ) -> Departure? {
        // Where he already stands there is nothing to look toward: a ride set down on its own place (a gust ending
        // at his watch) goes straight on, rather than showing the ride's last pose for the look.
        guard everyday, let last = lastMan, walker!.arrived, !last.hidden, point(of: aim) != nil, last.lift == 0
        else { return nil }
        // A thing's stop he is not at (`fetchAim`) he looks toward as toward a place.
        if aim.stop == nil {
            guard walker!.restingAt != aim.place, last.place != aim.place else { return nil }
            // A way that begins on a script edge plays its passage at once: the passage is his look ahead.
            if walker!.startsWithPassage(to: aim.place, run: aim.run) { return nil }
        }
        // A pose a script gave him that is no longer in charge goes with its props: he looks ahead standing. The
        // greeting is judged over the pose he is shown in, as the moment player judges it.
        var shown = last
        shown.pose = lastScript == nil || lastScript == running?.name ? last.pose : .stand
        var hold = Self.lookAheadSeconds
        if greeted, Self.canPlay(.greet, over: shown, atRest: true, world: world) {
            hold = max(hold, MomentPlayer.length(.greet))
        }
        return Departure(aim: aim, at: t + hold, pose: shown.pose, facingRight: last.facingRight)
    }

    /// Starts and ends his moments for this update and puts the frame that plays on him. The gesture once for each
    /// swarm that moves, in any motion but a still scene; the greeting, the cap's settle and his breaths only in
    /// everyday motion. A moment that may no longer play over him, or that a still scene would hold, ends at once, so
    /// none ever holds him.
    private mutating func updateMoments(
        _ man: inout ManPlacement, still: Bool, everyday: Bool, greeted: Bool, atRest: Bool, world: WorldSnapshot,
        signals: SceneSignals, at t: TimeInterval
    ) {
        func may(_ m: ManMoment) -> Bool { Self.canPlay(m, over: man, atRest: atRest, world: world) }
        // A still image would hold a moment's frame long after it: a still scene ends it.
        if let current = player.current, still || !may(current) || player.frame(at: t) == nil { player.stop() }
        // A moving swarm's gesture waits out the lead from the update the cue was first seen on, counted in scene
        // time, and has one chance, on the first update after it (with the slack of the ticks' sum, as
        // `DocScene.frameIndex` has): if it may not play then, it does not play for that cue. A cue gone before its
        // chance takes the chance with it.
        //
        // Where the gesture may not play over him as he stands, the theme's script for the sending (`sendRun`) starts
        // on that first update instead, and the gesture is made over its marked step. A swarm seen while that script
        // runs starts nothing.
        if let cue = signals.beckon?.cue, cue.kind == .swarm {
            let key = CueKey(tab: cue.tab, start: cue.start)
            if key != seenCue {
                seenCue = key
                gestureDue = cue.still ? nil : t + LightTimeline.leadSeconds
                if var r = running, r.sendMark != nil {
                    gestureDue = nil
                    // A new swarm while a forgone sending still holds its lead takes the mark's gesture back.
                    if r.sent, r.sendDue != nil, !cue.still {
                        r.sent = false
                        running = r
                    }
                } else if !cue.still, !still, !may(.send), let r = sendRun(over: man, atRest: atRest, at: t) {
                    running = r
                    gestureDue = nil
                }
            }
            if let due = gestureDue, t >= due - 1e-6 {
                gestureDue = nil
                if !cue.still, !still, may(.send) { player.start(.send, at: t) }
            }
            if cue.still { forgoSending() }
        } else {
            gestureDue = nil
            forgoSending()
        }
        // The gesture over the sending's marked step begins on the update that step is first in charge, and has that
        // one chance.
        if var r = running, let mark = r.sendMark, !r.sent, r.sendDue == nil, Self.state(of: r, at: t).index == mark {
            r.sent = true
            running = r
            if !still, may(.send) { player.start(.send, at: t) }
        }
        if greeted, everyday, may(.greet) { player.start(.greet, at: t) }
        if let end = walker!.runEndTick, end != seenRunEnd {
            seenRunEnd = end
            // Not where an alarm's script takes him: its first step moves what he takes up at once, and his arms
            // must be there for it.
            if everyday, !player.playing, running?.alarm == nil, may(.settle) { player.start(.settle, at: t) }
        }
        if everyday, may(.breathe) {
            if nextBreath == nil { nextBreath = t + breathGap(breaths) }
            if let next = nextBreath, t >= next, !player.playing {
                player.start(.breathe, at: t)
                breaths += 1
                nextBreath = t + breathGap(breaths)
            }
        } else {
            nextBreath = nil
        }
        man.moment = player.frame(at: t)
    }

    /// The seconds from breath `n` to the next, seeded.
    private func breathGap(_ n: Int) -> TimeInterval {
        Self.breathEvery + Self.breathJitter * (2 * FaceChooser.unit(n, seed: seed ^ 0xB4EA_7E00) - 1)
    }

    /// Where his eyes look, the first of these that holds: (1) ahead on a walk or a run, his mug's too, and his skis'
    /// walk (`skiCarry`'s walk and standing between two edges, not its end-on turn), and so with a thing in his arms
    /// or led (`hold`, `lead`); (2) toward
    /// where he goes while he waits to set off; (3) toward what moves near him: up at the swarm leaving his cap,
    /// at a theme's visitor that comes to him where he stands (Lighthouse's UFO), up toward a
    /// shooting star, and toward the garden when mushrooms begin to come up near him (`newMushroom`);
    /// (4) at what he does: down ahead at his float, his strike, his catch and the grill, now and then off the float
    /// while he fishes at rest with no script running (`fishGaze`), ahead after his cast and at the garden he
    /// conjures, up from his hammock; (5)
    /// aside now and then while he stands at rest; else straight. The first two, the look at a new mushroom, the
    /// glances off the float and the last need everyday motion, so in the saver modes, a still scene and with Reduce
    /// Motion his gaze moves only for what he does and, while the scene moves, for what else happens near him.
    private mutating func gaze(
        man: ManPlacement, atRest: Bool, still: Bool, everyday: Bool, at t: TimeInterval
    ) -> ManGaze {
        let standing = everyday && atRest && !man.hidden && man.pose == .stand && departure == nil
        if standing {
            if standSince == nil { standSince = t }
        } else {
            standSince = nil
        }
        let fishing = everyday && atRest && !man.hidden && man.pose == .fish && running == nil && departure == nil
        if fishing {
            if fishSince == nil { fishSince = t }
        } else {
            fishSince = nil
        }
        if everyday, !walker!.arrived,
            [.walk, .run, .carry, .hurry].contains(man.pose) || (man.pose == .skiCarry && man.frame < ManSkiCarry.turn)
                || (man.pose == .hold && man.frame < ManHold.turn) || (man.pose == .lead && man.frame < ManLead.turn)
        { return .ahead }
        if everyday, let d = departure { return toward(point(of: d.aim), from: man) }
        if !still {
            if man.moment?.moment == .send { return .up }
            if visitorComes(at: t), !man.hidden { return .up }
            if let until = pointUntil, t < until, let star = lastStar {
                let x = ShootingStar.startX(seed: star, width: Double(graph.width))
                let right = x >= Double(man.x) + Double(ManSprites.pointSize.width) / 2
                return ManGaze(dx: right == man.facingRight ? 1 : -1, dy: -1)
            }
        }
        if everyday, atRest, !man.hidden, !Self.sleeps(man), let right = newMushroom(at: t, by: man) {
            return ManGaze(dx: right == man.facingRight ? 1 : -1, dy: 0)
        }
        switch man.pose {
        case .fish: return fishSince.map { Self.fishGaze(at: t - $0, seed: seed) } ?? .downAhead
        case .bite, .land, .grill: return .downAhead
        // His eyes are on the garden he conjures, which he faces.
        case .cast, .conjure: return .ahead
        case .lie: return .up
        default: break
        }
        if let since = standSince, let dx = Self.sideGlance(at: t - since, seed: seed) { return ManGaze(dx: dx, dy: 0) }
        return .straight
    }

    /// Toward a point, a place's or a stop's (`point(of:)`), from where he stands: up when it lies above his feet by
    /// more than his height, else ahead or behind him, the way it lies.
    private func toward(_ point: (x: Int, y: Int)?, from man: ManPlacement) -> ManGaze {
        guard let p = point else { return .ahead }
        if p.y < man.feetRow - ManSprites.pointSize.height { return .up }
        if p.x == man.x { return .ahead }
        return ManGaze(dx: (p.x > man.x) == man.facingRight ? 1 : -1, dy: 0)
    }

    /// Whether mushrooms began to come up near him in the last `sproutGlanceSeconds`, and then whether the garden
    /// lies to his right: the nearer of the garden's two ends (`doc.spots`, where the scene draws them) is within
    /// `gardenNear` points of his middle, sideways and in height. Nil otherwise and without a garden. The second
    /// runs on the scene's clock from when the garden's last rising began (`roseAt`): for a commit that comes up
    /// within its sprout's time that is its own moment, so one whose sprout is over when he is first asked is not
    /// looked at, and commits that stand at once, with nothing seen to rise, turn no eyes.
    private func newMushroom(at t: TimeInterval, by man: ManPlacement) -> Bool? {
        guard let rose = roseAt, t >= rose, t - rose < Self.sproutGlanceSeconds, let (a, b) = gardenEnds() else {
            return nil
        }
        let middle = man.x + ManSprites.pointSize.width / 2
        func distance(_ end: (x: Int, y: Int)) -> Int { max(abs(end.x - middle), abs(end.y - man.feetRow)) }
        guard min(distance(a), distance(b)) <= Self.gardenNear else { return nil }
        return a.x + b.x >= 2 * middle
    }

    /// A theme's event comes to him where he stands: a script one of its events started, not one of his own
    /// activities, at a step that names no place.
    private func visitorComes(at t: TimeInterval) -> Bool {
        guard let r = running, let script = doc.scripts[r.name], !script.schedules.isEmpty,
            !SceneScript.signalled.contains(r.name),
            !doc.schedules.contains(where: { $0.activity && script.schedules.contains($0.kind) })
        else { return false }
        return Self.state(of: r, at: t).step.map { $0.place == nil } ?? false
    }

    /// The side of the glance aside `elapsed` seconds after he came to rest in `stand` falls in, −1 or 1; nil outside
    /// one. Glance n, from 1, starts at n × `sideGlanceEvery`, moved by a hash of n and the seed.
    static func sideGlance(at elapsed: TimeInterval, seed: UInt64) -> Int? {
        guard elapsed.isFinite, elapsed >= 0 else { return nil }
        let salted = seed ^ 0x51DE_6A2E
        let slot = Int(min(elapsed / sideGlanceEvery, 1e12).rounded(.down))
        for n in max(slot - 1, 1)...max(slot + 1, 1) {
            let start = Double(n) * sideGlanceEvery + sideGlanceJitter * (2 * FaceChooser.unit(n, seed: salted) - 1)
            if elapsed >= start && elapsed < start + sideGlanceSeconds {
                return FaceChooser.unit(n &+ 7_919, seed: salted) < 0.5 ? -1 : 1
            }
        }
        return nil
    }

    /// Where his eyes are `elapsed` seconds after he came to rest fishing with no script running: on the float
    /// (`.downAhead`), but in glance n, from 1, which starts at n × `fishGlanceEvery` moved by a hash of n and the
    /// seed by up to `fishGlanceJitter` either way: out to sea (`.ahead`) for `fishSeaSeconds`. The first can start
    /// no sooner than 6 s in, and two glances are at least a second apart.
    public static func fishGaze(at elapsed: TimeInterval, seed: UInt64) -> ManGaze {
        guard elapsed.isFinite, elapsed >= 0 else { return .downAhead }
        let salted = seed ^ 0xF15B_0B00
        let slot = Int(min(elapsed / fishGlanceEvery, 1e12).rounded(.down))
        for n in max(slot - 1, 1)...max(slot + 1, 1) {
            let start = Double(n) * fishGlanceEvery + fishGlanceJitter * (2 * FaceChooser.unit(n, seed: salted) - 1)
            if elapsed >= start && elapsed < start + fishSeaSeconds { return .ahead }
        }
        return .downAhead
    }

    /// A shooting star lasts 0.9 s; he points at it for 1.5 s from where it began.
    private mutating func noteShootingStars(world: WorldSnapshot, at t: TimeInterval) {
        for e in world.events where e.kind == "shootingStar" && e.age < Self.pointSeconds {
            guard lastStar != e.seed else { continue }
            lastStar = e.seed
            pointUntil = t + Self.pointSeconds - max(0, e.age)
        }
    }
}

extension Director.Descent {
    /// His height at `t`, in whole points.
    func height(at t: TimeInterval) -> Int {
        max(0, Int((Double(from) - Director.descentSpeed * max(0, t - at)).rounded(.up)))
    }
}

extension ManPlacement {
    /// Shows him in `pose` at its frame for the scene's clock `t`, or holding `frame` (kept within the pose's frames)
    /// when one is given, facing as given or as he did.
    mutating func show(_ pose: ManPose, facingRight: Bool?, at t: TimeInterval, frame held: Int? = nil) {
        self.pose = pose
        let count = max(ManSprites.frames(pose).count, 1)
        frame = held.map { min(max($0, 0), count - 1) } ?? Int(t * ManSprites.frameRate(pose)) % ManSprites.cycle(pose)
        if let facingRight { self.facingRight = facingRight }
    }
}
