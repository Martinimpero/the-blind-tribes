"""Content of the development plan decision sheet. Each item:
(id, section, blocks_next_step, title, question, today, proposal_html, why_html, alternatives_html, cost_html)
Cost lines use rough sizes: S = about a day, M = several days, L = a week or more of focused work."""

GLOSSARY = [
 ("Host / guest", "The host is the player whose computer runs the game rules (creatures, food, damage). The guest is the second player. In solo play you are a host with no guest."),
 ("Terrain stack", "The code that makes caves out of a 3D grid of rock density instead of hand-placed walls: it stores the rock, draws it, lets creatures and players collide with it, finds paths through it, and computes how sound travels through it. Digging works on this stack."),
 ("Navigation graph", "A map of every spot a creature can stand on and how spots connect, used for path finding. In terrain caves it updates when the rock changes."),
 ("Edit log (TerrainSync)", "A list of every dig, in order, that the host keeps and sends to the guest so both see the same tunnels. Written and tested, but not yet connected to the playable game."),
 ("Clearance", "How tall a gap must be for a creature to fit. The predator needs 1.2 m. The player's body is about 0.7 m tall standing and 0.4 m crawling (the camera sits higher)."),
 ("Sound signature", "The pattern of noises an entity makes (steps, breathing, calls). Other entities and players detect these to find each other."),
]

SECTIONS = [
 ("A", "Direction and process", "Where we are going and how we tell the lead."),
 ("B", "Session flow: start screen, lobby, play, end", "What a complete session looks like from launching the program to exiting it."),
 ("C", "Digging and terrain deformation", "The mechanic, its consequences, and what has to exist underneath it."),
 ("D", "Entities in the world", "What kinds of things live in the cave and how we build them so adding more is cheap."),
 ("E", "Perception, presentation, settings", "How the player reads the world and tunes the game to their machine."),
 ("F", "Quality and process", "How we keep it working while it grows."),
 ("G", "Roadmap order", "The milestones in the order I would build them, so you can reorder or cut."),
]

ITEMS = [
# ---------------------------------------------------------------- A
("A1","A",True,"What is the next milestone?",
 "Is the next milestone a complete playable loop (menu, lobby, session, end, back to lobby) before any new mechanic?",
 "The menu and the core loop exist: you can start solo, host or join, hunt prey, push food home, get hurt, be revived, and see a won or lost banner. After the banner nothing happens, there is no waiting room, no way to leave a session cleanly, and to switch cave or seed you restart the program.",
 "<p>Call the milestone <b>Session Flow</b>. It delivers one unbroken path: launch, menu, lobby, play, end screen, back to the lobby, play again, without ever restarting the program, on both cave types, solo or two players.</p>"
 "<p>Technically it is a small state machine (Menu, Lobby, Playing, Ended) that the host owns and the guest mirrors, plus four screens: lobby, end screen, pause overlay, settings. B1 to B8 and E3 detail each piece.</p>",
 "<p>Every later feature has to be tried many times by you and by testers. Today each trial means closing the program and restarting with the right flags. Digging adds a lobby option (on or off) that does not exist yet. And the lead wants a human session where testers are not coached: a dead-end banner and a missing lobby would be the first thing they hit and would drown out feedback about the game itself.</p>",
 "<p><b>Start digging first.</b> You would see the core fantasy sooner, but digging needs the lobby toggle, needs a clean reset between runs (edits must be thrown away), and any human test would still stall at the banner.<br><b>Keep polishing the caves.</b> Pure polish with no new capability; the lead has already asked us to stop expanding terrain.</p>",
 "<p><b>Size M.</b> Main risk: both computers must change scene and build the same cave at the same moment. The existing two-peer network tests cover most of that. It unlocks the first human test and the digging toggle.</p>"),

("A2","A",False,"Telling the lead",
 "The lead asked for human validation first and for no new design documents. How do we report that the order has changed?",
 "Report No. 5 and the excavation proposal are approved. The lead's last instruction was to validate with two humans before building player digging. You have now chosen to test only once there is a playable loop. This sheet is an internal decision record, not a design document.",
 "<p>In the next status report add a short \"Change of order\" box: what we are building now (Session Flow), why (testers need a complete loop to give useful feedback), and the new test date (right after Session Flow). Also state that digging stays unstarted until that test.</p>"
 "<p>No separate document. The decisions on this sheet are summarised in the report in plain language, and the filled sheet is kept in the repository as the record.</p>",
 "<p>The lead has been steering carefully (pause terrain, validate, do not expand the generator). A silent reordering would look like drift; a two-line note keeps trust and gives them the chance to object before we build.</p>",
 "<p><b>Ask for approval first.</b> Safer but slows you down by a review cycle for what is a sequencing change inside the approved scope.<br><b>Say nothing until the next report.</b> Fastest, but risks the lead finding out afterwards.</p>",
 "<p><b>Size S.</b> No risk to the game. Risk is only to the working relationship if the lead objects strongly.</p>"),

("A3","A",False,"When do humans test?",
 "When does the first two-human session happen, and what is tested in it?",
 "A tester zip and a blank observer sheet are ready. The observer sheet is built around the current mechanics on both caves. Nothing has been human-tested yet; all results so far are from bots and measurements.",
 "<p>Test sequence: <b>Test 1</b> immediately after Session Flow (M1): both caves, current mechanics, testers who have never seen the cave, no explanations. Goal: do they understand the world from pulses and sound, do they cooperate, where do they get stuck or bored. <b>Test 2</b> after Digging v1 (M3): same testers if possible, focus on whether digging is understood, whether it feels risky and rewarding, and whether tunnels change how they play.</p>"
 "<p>No human testing between those points. In between I rely on automated bot sessions and the headless suites.</p>",
 "<p>Bots prove the game cannot get stuck, but they cannot tell you whether the cave is readable or the predator is scary. Two human sessions at the two moments that matter most gives real evidence without constant interruptions to development.</p>",
 "<p><b>Test after every milestone.</b> More evidence, but each session costs you and the testers hours and delays the next build.<br><b>One test at the very end.</b> Risks building digging on a loop that humans find confusing.</p>",
 "<p><b>Size S</b> (preparation: update the observer sheet and tester zip). Risk: testers unavailable. Mitigation: bot runs continue to guard against regressions.</p>"),

("A4","A",False,"Project scope statement",
 "Is the product a two-player cooperative stealth game in dark caves, where players are blind, perceive through sound and pulses, and are hunted?",
 "The README describes the prototype from the original specification: week 1 cave and perception, week 2 solo hunt, week 3 multiplayer. It does not state the long-term product in one place, so every new feature (digging, new creatures) is judged against whatever we each remember.",
 "<p>Write one paragraph in the README, kept to about five sentences: who the players are (a blind tribe), what they do (hunt and carry food home, protect each other), what is dangerous (a quiet ambush predator and their own noise), and how they perceive the world (sound pulses, ground vibration). Use it as the test for every proposal: if it does not serve this, it waits.</p>"
 "<p>Your correction on this sheet becomes that paragraph.</p>",
 "<p>You asked how the entities, digging and the rest fit together. A short written anchor prevents drift, such as the terrain work that grew bigger than the game around it.</p>",
 "<p><b>Leave it implicit.</b> Costs nothing today, costs a lot when we disagree later about whether something belongs.<br><b>Write a full design document.</b> The lead said no new design documents; one paragraph is not that.</p>",
 "<p><b>Size S.</b> No technical risk.</p>"),

# ---------------------------------------------------------------- B
("B1","B",True,"Lobby scope",
 "What exactly should the lobby do?",
 "The menu lets the host choose the cave and start; the game opens immediately. A guest who connects later appears in a game already running. There is no screen where both players see each other, agree to begin, or where the host can change options before the cave loads.",
 "<p>A single lobby screen with these parts:</p>"
 "<ul><li><b>Host controls:</b> cave type (handcrafted or generated), seed number (generated only), a checkbox \"Allow digging\" (greyed out until digging exists), a Start button that is enabled only when both players are Ready.</li>"
 "<li><b>Both see:</b> the two player names, connected or waiting, and each player's Ready state. The host's chosen options are shown to the guest read-only.</li>"
 "<li><b>Solo:</b> skips the lobby and goes straight in, exactly as now.</li>"
 "<li><b>Leaving:</b> a Back button on both sides; if the host leaves the guest gets a message and returns to the menu.</li></ul>"
 "<p>On Start, the host tells the guest which cave and seed to build, both load, and the session begins together.</p>",
 "<p>It fixes the biggest awkwardness in the current multiplayer: the guest joining a world that is already running, and options being fixed before anyone connects. It also gives digging its on/off setting and testers a clear \"we are ready\" moment.</p>",
 "<p><b>No lobby, keep joining mid-game.</b> Simplest, but breaks resets between runs and options changes.<br><b>Full lobby with chat, team settings, map votes.</b> Far more work than a two-player game needs.<br><b>Auto-start when the guest connects.</b> Easy, but removes the chance to pick options.</p>",
 "<p><b>Size M.</b> Risk: loading the same cave on both machines at the same time. The seed and cave type are small data, so the network cost is trivial; the risk is in the scene change, which the existing net tests already exercise.</p>"),

("B2","B",False,"Player count",
 "Stay at exactly two players, or design for three or four?",
 "Everything is tuned for two: the food goal, how long a rescue takes, the number of creatures, the sound and pulse budget, and the network update rate. The code already keeps players in a list, so a third player would mostly work mechanically.",
 "<p>Stay at <b>two</b> for this plan. Do not add lobby slots for more. Keep the player list generic so more can be added later without rewriting, but do not spend time tuning or testing beyond two.</p>",
 "<p>Each extra player multiplies network traffic, sound processing, and balance work (the predator would need to scale, rescue needs spare players, food needs to scale). It also dilutes the intimate two-person tension that stealth co-op does well.</p>",
 "<p><b>Support up to four.</b> Bigger audience and more social, but a large amount of tuning and a heavier network model for a game that has not yet been validated at two.<br><b>Solo-only mode as primary.</b> Already works, but loses the point of the game.</p>",
 "<p><b>Size S</b> to keep at two. Choosing four would be <b>L</b> and would delay everything else.</p>"),

("B3","B",False,"Player identity",
 "Do players need names or colours?",
 "The two players are shown as Player 1 and Player 2. Players do not see each other in the way a normal game shows teammates; they perceive each other through sound and pulses.",
 "<p>A single name field in the menu (default: your computer's user name, editable), shown in the lobby, in the downed and rescue messages, and on the end screen. No colours or avatars. The name is sent to the other player when they connect.</p>",
 "<p>Names make the lobby and end screen feel like a session between two people and make bug reports clearer (\"Ana died, Ben rescued\"). Colours add little since players are blind and perceive each other as pulses.</p>",
 "<p><b>No names.</b> Zero work; slightly colder.<br><b>Colours as well.</b> Extra rendering work for a feature that the perception style makes hard to see.</p>",
 "<p><b>Size S.</b> Risk: none significant. Names are only text sent at connect time.</p>"),

("B4","B",True,"Win and lose rules",
 "Confirm the rules for how a session ends.",
 "A session is won when the food goal (2) has been brought to the start chamber. It is lost when both players are dead. There is no timer. Players can be injured, downed (60 s to bleed out) and revived by a teammate holding E for 4 s within 1.2 m. If one player leaves or disconnects, nothing defined happens.",
 "<p>Keep win and lose exactly as they are, with no timer. Add four missing rules:</p>"
 "<ul><li>A player who chooses <b>Leave session</b> counts as out (the same as dead for the loss rule), and the other player continues.</li>"
 "<li>If the <b>guest</b> disconnects, the host continues solo and sees a message.</li>"
 "<li>If the <b>host</b> disconnects, the guest sees \"Host left\" and returns to the menu (the guest cannot run the game alone).</li>"
 "<li>Closing the window counts as leaving, so the other player is told rather than left waiting.</li></ul>",
 "<p>The existing rules are the heart of the cooperative tension and bot sessions already confirm they are winnable in 2 to 6 minutes. The gaps are only the edge cases, and those are the ones testers will hit.</p>",
 "<p><b>Add a timer.</b> Creates urgency but also unfair losses when players are cautious, which is the whole game.<br><b>Host migration (guest takes over).</b> Correct but a large networking project; not worth it for a two-player test.<br><b>Lose when one dies.</b> Removes rescue play.</p>",
 "<p><b>Size S</b> to <b>M</b>. Risk: edge cases in disconnects. They are testable with the existing two-process net test.</p>"),

("B5","B",False,"End screen and what follows",
 "What does the player see after winning or losing, and what can they do?",
 "A banner reading SESSION WON or SESSION LOST appears over the game. The host computes it; the guest does not reliably see it. The game then just keeps running behind the banner.",
 "<p>On end, the host freezes the creatures and sends the result to both players. Both see an end screen with the result, session time, food delivered, hits taken, deaths and rescues, then two buttons:</p>"
 "<ul><li><b>Back to lobby</b> (host also has <b>New seed</b> for generated caves). Everyone returns to the lobby with Ready cleared.</li>"
 "<li><b>Main menu</b> to leave the session entirely.</li></ul>"
 "<p>Digging edits and the carcass positions are discarded on the way back so each run starts clean.</p>",
 "<p>A game with no ending feels unfinished and, worse, leaves testers unsure whether they did well. The statistics give testers something to talk about and give you data for the report.</p>",
 "<p><b>Auto-restart immediately.</b> Fast but gives no breathing space to talk about the run.<br><b>Add scoring and ranks.</b> A progression system the lead has not asked for.</p>",
 "<p><b>Size M</b> (the cleanest part is resetting the world between runs). Risk: leftover state between sessions; I will cover it with a repeat-run test.</p>"),

("B6","B",False,"Pause and leaving",
 "What does the Esc key do, and how does a player leave?",
 "Esc releases the mouse so you can click outside the window, and nothing else. There is no menu, no way to quit except closing the window, and the world cannot truly pause in multiplayer.",
 "<p>Esc opens an overlay that frees the mouse and shows: <b>Resume</b>, <b>Settings</b>, <b>Leave session</b> (back to menu, tells the other player), <b>Quit game</b>. The world keeps running while it is open, even in solo, so solo and multiplayer behave the same and nobody can use pause to escape the predator.</p>",
 "<p>Without a menu, players have to alt-tab and kill the program, which is exactly the kind of thing that makes testers think the game is broken. Keeping the world live avoids a pause exploit and keeps the code simple.</p>",
 "<p><b>True pause in solo.</b> Comfortable, but creates two different behaviours to test and balance.<br><b>No menu, Esc quits.</b> Dangerous; players hit Esc by habit.</p>",
 "<p><b>Size S</b>. Low risk.</p>"),

("B7","B",False,"Dead players",
 "What does a dead player do for the rest of the session?",
 "A dead player stops moving and the session continues for the other; if both are dead the session is lost. The earlier spec deferred spectating. The perception view (pulses, contours) is computed for each player's own position, so showing another player's view is not free.",
 "<p>A dead player sees a black screen with a short message, and <b>hears</b> what their teammate's sound events produce (footsteps, calls, creature sounds near the teammate), at the teammate's position. No camera follow and no pulses. They can open the pause overlay to leave.</p>",
 "<p>It fits the theme (the dead are blind and only hear), it keeps the dead player engaged without work on a second rendering path, and it costs little to build because the sound system already works from a position.</p>",
 "<p><b>Full spectate camera.</b> Nicer, but needs the perception effect to render from another viewpoint; a large change.<br><b>Immediate return to lobby.</b> Simplest but ends the dead player's experience abruptly while the other still plays.</p>",
 "<p><b>Size S</b> to <b>M</b>. Risk: low.</p>"),

("B8","B",False,"Online play",
 "How will two people on different networks connect?",
 "The game uses a direct connection to the host's IP address over UDP port 24680. On a home network this means the host has to forward that port in the router, which most testers cannot do. LAN and same-machine tests work today.",
 "<p>Keep direct connection for now. In the lobby and handout, show the host's local address and public address (if available) and a short checklist for forwarding the port. If the first human test shows testers cannot connect, add a relay (a small server or a platform service) as a separate task.</p>"
 "<p><b>I need from you:</b> where will the game be distributed (itch.io, Steam, only private testers)? That decides which relay options exist.</p>",
 "<p>A relay is a project of its own (account, hosting or platform integration, privacy and cost). Building it before knowing whether anyone struggles would be wasted effort.</p>",
 "<p><b>Build a relay now.</b> Removes the biggest barrier to remote play but costs time and depends on the platform you choose.<br><b>Use a VPN-like tool (e.g. a mesh VPN) for testers.</b> Zero code, small setup for each tester.</p>",
 "<p><b>Size S</b> now (address display and a checklist), <b>L</b> later if a relay is needed.</p>"),

# ---------------------------------------------------------------- C
("C1","C",True,"Dig scope",
 "Confirm the approved scope for digging as it will be built.",
 "The lead approved: horizontal or gently sloping tunnels (about 15 degrees up or down), earth, sediment and soft rock diggable, hard rock never. Excluded: cave-ins, stamina, digging progression. The terrain stack already supports carving a sphere out of the rock with a tool \"power\" that must meet the material's hardness.",
 "<p>Version 1 digging carves tunnels about 0.9 m wide following where the player looks, but never steeper than about 15 degrees from horizontal (the brush is clamped). Hard rock refuses to be carved and gives a distinct blocked sound so the player learns the limit. No shafts, no stairs, no vertical digging.</p>"
 "<p>The reason for the slope limit is the player, not the terrain: players and creatures walk, they do not climb. A steep tunnel would be a wall to them. The terrain itself can represent any shape, so lifting the limit later is a setting, not a rewrite.</p>",
 "<p>It is the scope the lead already approved, it keeps tunnels usable by every entity that walks, and it keeps version 1 small enough to test thoroughly.</p>",
 "<p><b>Free 3D digging (any direction).</b> Needs climbing and falling mechanics and 3D creature movement; much bigger.<br><b>Tunnels only at fixed heights.</b> Simpler maths but feels artificial.</p>",
 "<p><b>Size M</b> for the mechanic itself; the prerequisites are in C5 and C6. Risk: tunnels that look right but are too tight for the real capsule; the plan includes a real-capsule test.</p>"),

("C2","C",True,"How the player digs",
 "What is the control, and how does digging feel?",
 "Left mouse is the sonar click, right mouse the call, E interacts and pushes food, C toggles crawl, Space pounces, Q dodges, Shift runs, Ctrl creeps, Z and X are tribe calls. F is free.",
 "<p>Hold <b>F</b> while facing diggable material within about 1.2 m. The player scrapes in place (they are not walking), so while digging movement speed is near zero and the body makes a steady scraping rhythm. Carving is continuous: roughly 0.4 m of tunnel per second in earth, slower in soft rock; a few seconds of progress per body length. Digging works standing or crawling; crawling is the natural stance for the 0.9 m tunnel.</p>"
 "<p>Visually the player sees the pulse contours shift as the tunnel opens; audibly they hear scraping that changes per material. Releasing F stops immediately.</p>",
 "<p>Holding a key matches the rest of the interactions (hold E to push or revive) and makes digging a visible commitment in time and noise. Standing still while scraping is both biological (claws) and creates the tension: digging is a moment of vulnerability.</p>",
 "<p><b>Use left mouse.</b> Natural, but clashes with the sonar click.<br><b>Toggle dig mode.</b> Fewer finger presses but easier to forget you are noisy.<br><b>Automatic digging by walking into soft rock.</b> Very cheap, but makes accidental tunnels and noise.</p>",
 "<p><b>Size M</b> (control, brush clamp, animation of progress). Risk: tuning the speed; I will expose it as a number so it can be changed without code.</p>"),

("C3","C",False,"What digging costs",
 "If there is no stamina, what stops digging from being free and always the best option?",
 "The lead ruled out stamina and progression. Noise already matters in the game: running is loud, creeping is quiet, and the predator hunts by sound.",
 "<p>The cost is <b>time and noise</b>. While digging, the player emits a loud, localised sound and a ground vibration. Every second of digging is a second the predator might hear. Digging in soft rock is louder than in soft earth, so players choose where to dig and when, ideally while the predator is far away or distracted. A teammate can keep watch.</p>",
 "<p>It reuses the game's own tension (sound is danger) instead of adding a new meter, and it gives teammates something to coordinate: one digs, one listens.</p>",
 "<p><b>Digging makes your tool dull.</b> Adds inventory and progression, which was ruled out.<br><b>Digging attracts only when the predator is close.</b> Removes the risk.</p>",
 "<p><b>Size S</b>, mostly tuning. Risk: too loud and nobody digs, too quiet and everyone digs everywhere. The first human test with digging will settle it.</p>"),

("C4","C",False,"Digging sensory feedback",
 "What does digging sound and feel like, and what can detect it?",
 "The terrain stack already has material types (earth, sediment, soft rock, hard rock, masonry), a module that models how sound travels through rock and air, and a ground-vibration (tremor) system that creatures and the player's ground sense use.",
 "<p>Each material has its own scrape: earth soft and dull, sediment gritty, soft rock a louder rasp. Small debris falls and dust particles drift for a moment (cosmetic only, nothing hurts the player). The ground carries a vibration at about the level of walking fast. The predator treats this like any loud action: it hears it, turns toward it, and may investigate.</p>"
 "<p>The player hears their own scrape and also feels it through the same pulse and ground sense that tells them other things are nearby.</p>",
 "<p>Sound is the game's information channel, so digging must be expressed in sound. Tying it to the existing materials means we do not invent a new audio system.</p>",
 "<p><b>Silent digging.</b> Makes tunnels a free hiding place.<br><b>Very loud digging.</b> Makes digging a last resort.<br><b>Real recorded sounds.</b> Better, but see E2.</p>",
 "<p><b>Size M</b> (sounds, particles, vibration event). Risk: the procedural sounds may be unconvincing; E2 covers whether to switch to recorded sounds.</p>"),

("C5","C",True,"Multiplayer digging",
 "Who can dig, and how do both players see the same tunnel?",
 "A synchronisation module (TerrainSync) is written and tested: the host keeps an ordered list of edits, validates each one (range, rate limit of 8 per second, tool power), and sends the seed plus the list to the guest, with checksums to detect drift. It is not yet connected to the playable game; the generated cave is currently built independently on each computer from the seed.",
 "<p>Connect TerrainSync into the generated cave so that: (1) the guest builds the same cave from the seed, then replays the host's edit list; (2) when either player digs, the request goes to the host, which validates and applies it, then tells the guest; (3) both rebuild the changed part of the mesh next frame. The host cannot be cheated by the guest's request, and simultaneous digs combine correctly because carving only ever removes rock (it cannot undo another dig).</p>"
 "<p>Both players can dig. Digging is off by default: the lobby checkbox from B1 enables it, and the tester build leaves it off unless the lead's test needs it.</p>",
 "<p>Cheating is not the concern in a cooperative test; consistency is. Without this, two players could see different tunnels, which would silently break the game. The module is already written and tested, so this is wiring.</p>",
 "<p><b>Send the whole changed region instead of edits.</b> Simpler concept but heavy on network traffic as tunnels grow.<br><b>Let each side dig locally and reconcile.</b> Fast to feel, hard to keep identical.<br><b>Only the host digs.</b> Easy, but breaks the cooperative fantasy.</p>",
 "<p><b>Size M</b>. Risk: late joiners and reconnects need the full edit list; tested for the initial join, not for reconnect (not supported anyway).</p>"),

("C6","C",True,"Creatures and dug tunnels",
 "Do creatures use tunnels the players dig, and which of them fit?",
 "Players move in 3D, but prey and the predator move on a flat 2D grid at a fixed height. This works for the handcrafted cave and flat generated floors. A tunnel that slopes, or a floor that has been dug lower, cannot be represented on that grid. The terrain stack already has a 3D navigation graph that updates when rock changes, but creatures do not use it yet.",
 "<p>Move prey and predator to the 3D navigation graph, within the same slope limit as players. The graph already respects clearance: the predator needs 1.2 m, so a 0.9 m tunnel is a <b>refuge only the player can enter</b>; prey (smaller) can fit in tunnels but would be easy prey. When the player digs a new tunnel, creatures notice it as soon as the graph updates (about a frame later).</p>"
 "<p>This does not change how creatures decide what to do; it only changes where they can walk.</p>",
 "<p>It is the single biggest technical prerequisite of digging: without it a dug tunnel would be invisible to creatures, or worse, creatures would walk through rock. It also produces the best emergent play in the whole idea: tunnels as safe routes and ambush spots.</p>",
 "<p><b>Creatures ignore tunnels.</b> Simplest, but then digging is a cheat that makes the predator irrelevant.<br><b>Make tunnels big enough for the predator.</b> Removes the refuge idea.<br><b>Let creatures dig too.</b> See D4.</p>",
 "<p><b>Size L</b> for the whole creature movement change; the largest item in the plan. Risk: regressions in prey and predator behaviour. I would protect it with the existing creature route tests and the bot sessions on both caves.</p>"),

("C7","C",False,"Handcrafted cave",
 "Should the handcrafted cave stay as a permanent part of the game?",
 "It is an older, separate cave built from hand-placed shapes with fixed landmarks (a crawl tunnel, the start chamber, hiding crevices). It cannot be dug, and it uses a different code path from the generated cave. It is also the baseline that the lead wants humans to test.",
 "<p>Keep it as the <b>tutorial and baseline</b> until digging is human-tested. Digging is only available in generated caves. After the second human session decide whether to retire it, convert it to a generated cave with the same landmarks, or keep it as a hand-built level.</p>",
 "<p>Removing it now would lose the lead's baseline and a cave that testers have already seen. Keeping two code paths forever is expensive, so the decision is scheduled, not postponed indefinitely.</p>",
 "<p><b>Retire it now.</b> Cleaner code, but loses the baseline just before the first human test.<br><b>Make it diggable.</b> Large rework of a separate system with little value if the generated cave replaces it.</p>",
 "<p><b>Size S</b> to keep. Retiring later would be <b>M</b>.</p>"),

("C8","C",False,"Other terrain changes",
 "Do we want any deformation other than digging: filling or sealing tunnels, creatures breaking walls, flowing water?",
 "The terrain stack can only remove rock today; adding rock back is possible technically but would invalidate the guarantee that simultaneous edits combine safely. The lead forbade cave-ins and generator expansion.",
 "<p>None in version 1. The most promising candidate for later is <b>back-filling</b>: packing earth behind you to seal a tunnel and hide your trail. It would add a second kind of edit and a rule for how to merge it with digs (host decides order). Keep it as a documented idea, not a task.</p>",
 "<p>Each new kind of change multiplies synchronisation and testing. Digging alone gives plenty to learn from the first tests.</p>",
 "<p><b>Add back-filling in version 1.</b> Rich tactical play but doubles the testing and needs a conflict rule.<br><b>Add collapses.</b> Forbidden by the lead.</p>",
 "<p><b>Size S</b> to document, <b>L</b> to build later.</p>"),

("C9","C",False,"Persistence and performance",
 "Do dug tunnels persist, and what is the performance limit?",
 "Rebuilding the visible mesh after a change is already grouped so that only changed chunks are rebuilt once per frame. The F2 HUD shows the frame rate and the worst frame in the last five seconds.",
 "<p><b>Persistence:</b> edits last for the session only; Back to lobby and New seed discard them. No save files.</p>"
 "<p><b>Budget:</b> while digging, steady 60 frames per second on the test PC and no single frame above 25 ms. I will measure with the HUD and a headless probe that digs continuously for a minute. If it exceeds the budget, the fix is to limit how often digs are applied (already 8 per second) and the size of each carve.</p>",
 "<p>Saving would force us to decide on file formats and cheating questions before we know if digging is fun. A numeric budget turns \"feels laggy\" into a testable statement.</p>",
 "<p><b>Persist edits between sessions.</b> Makes caves into bases, which is a different game.<br><b>No budget.</b> Easy until the first complaint.</p>",
 "<p><b>Size S</b>. Risk: slower PCs than yours; the first test will tell.</p>"),

("C10","C",False,"Generator status",
 "Keep the cave generator frozen while we build the flow and digging?",
 "The generator makes a cave from a seed: rooms, tunnels, materials, spawn points. The lead said not to expand it. Seed 1 is the validated cave; other seeds work but have not been inspected.",
 "<p>Bug fixes only. New room types, cave themes, bigger caves, water and so on wait until digging has been human-tested. If a bug appears on seed 1 it gets fixed; other seeds are for experimentation.</p>",
 "<p>The generator is the largest area of rework risk: every change moves creature spawns, routes and digging results. Freezing it keeps the tests meaningful.</p>",
 "<p><b>Expand the generator in parallel.</b> More content, but invalidates the validated seed and the lead's instruction.</p>",
 "<p><b>Size S</b>. No risk.</p>"),

# ---------------------------------------------------------------- D
("D1","D",True,"Entity categories",
 "Which kinds of entities should the world have, and which do we build next?",
 "Today: two players, three prey (flee and are hunted), one ambush predator (quiet, patient, lethal), a food carcass the players carry or push, and ambient sound sources (a drip, a stream) that are not creatures.",
 "<p>Six categories, so every future idea has a place:</p>"
 "<ul><li><b>Tribe</b> (players): blind, pulse and sound based.</li>"
 "<li><b>Prey</b>: small animals that flee, the food source.</li>"
 "<li><b>Predators</b>: threats that hunt by sound. Today one archetype (ambusher); a second, a loud territorial heavy, is noted for later (D3).</li>"
 "<li><b>Ambient fauna</b>: harmless creatures (bats, insects, small scuttlers) that make noise and move, creating false leads and a living cave. They never harm and never feed the tribe.</li>"
 "<li><b>Objects</b>: food, and new items such as <b>throwable stones</b> that make a noise where they land (a decoy).</li>"
 "<li><b>Environment</b>: water, dripping, and fixed sound beds.</li></ul>"
 "<p>Next to build: <b>ambient fauna</b> and <b>throwable stones</b>, before any new predator.</p>",
 "<p>Sound is the game's information channel, so the cheapest way to deepen the world is to add more sound sources with meaning. Ambient fauna makes the cave feel alive and trains players to listen rather than react to every noise; stones give players an active way to manipulate what creatures hear, which pairs well with digging.</p>",
 "<p><b>Add a new predator first.</b> More danger, but balance needs human data and the digging refuge changes everything about predators.<br><b>Add more prey types.</b> Content without new decisions.<br><b>Allied NPC tribe members.</b> A big AI and design topic; the game is about two people.</p>",
 "<p><b>Size M</b> each for ambient fauna and for stones. Risk: ambient noise that masks important cues; keep it quiet and always distinguishable (signatures, D8).</p>"),

("D2","D",True,"Shared entity framework",
 "Should we create a common base for creatures before adding more kinds?",
 "The player, prey and predator each contain their own movement, hearing, sound signature and state code. They share ideas but not code, so a change in how sound or movement works has to be copied three times, and a new creature would be a fourth copy.",
 "<p>Introduce one <b>Creature</b> base that handles: identity, faction, size class, sound signature, hearing and vision limits, movement on the navigation graph, and tuning loaded from a data file. Prey and predator become short scripts that only add their decision logic (flee, hunt). The player stays separate (it has input and a camera) but uses the same sound signature and movement helpers where possible.</p>"
 "<p>I would do this together with C6 (creatures onto the 3D navigation graph) so creatures are touched once, not twice.</p>",
 "<p>It makes adding ambient fauna, a second predator or a burrower mostly data and a small decision script. It also removes duplication, so a fix to how creatures hear or move is made once.</p>",
 "<p><b>Keep copy-pasting.</b> Faster for the next creature, slower for every one after.<br><b>Use a large generic entity-component system.</b> Powerful, but overkill for this size and risky to retrofit.</p>",
 "<p><b>Size L</b> if done alone, <b>M</b> extra if merged with C6. Risk: behaviour regressions. The existing route tests, 85 unit tests and bot sessions are the safety net.</p>"),

("D3","D",False,"Second predator",
 "Build a second predator archetype, for example the loud, slow, territorial one noted for the lead?",
 "The notes for the lead record that the current predator was reshaped into a quiet ambusher, and that a loud heavy territorial predator remains a possible separate archetype. It is not built.",
 "<p>Not now. After digging is human-tested, design the second predator around what digging did to the game: if tunnels are too safe, a predator that can follow into tunnels (or detect digging from far away) makes sense; if tunnels are risky enough, a territorial heavy that guards a room could add variety.</p>",
 "<p>Predator design depends on how players use tunnels, and we cannot know that before the second human test. Building it now would be guessing.</p>",
 "<p><b>Build it now for variety.</b> More content, but likely to be redone after digging.<br><b>Never add one.</b> Possible, but leaves only one threat.</p>",
 "<p><b>Size M</b> after the framework exists (D2). No cost today.</p>"),

("D4","D",False,"Burrowing creatures",
 "Creatures that dig their own tunnels?",
 "The carve operation in the terrain stack takes a position, a radius and a tool power, and does not care who calls it. A creature could call it exactly as the player does.",
 "<p>Not now. Keep the dig function entity-neutral (no player-specific code in it) so a burrowing creature, a worm that tunnels toward noise for example, can be added later by calling the same function. Document that rule in the code.</p>",
 "<p>It is a strong idea (the world changes without players), but it needs creature navigation through changing terrain, which comes from C6, and balance data from humans.</p>",
 "<p><b>Build a burrower first.</b> Impressive demo, but a hard AI and balance problem before the basics are validated.</p>",
 "<p><b>Size S</b> to keep the function neutral. A real burrower would be <b>L</b>.</p>"),

("D5","D",False,"Prey and food loop",
 "Should prey respawn, and how scarce is food?",
 "Three prey in the cave and a food goal of two. Bot sessions win in one to six minutes, depending on the cave and path; human times are unknown.",
 "<p>No respawn; the food goal stays at two for now. After the first human test, adjust the number of prey and the goal using observed session times: aim for sessions of about 10 to 15 minutes with real tension, not 3.</p>",
 "<p>Balancing from bot data would be guessing; bots do not hesitate, do not get scared and do not cooperate in human ways.</p>",
 "<p><b>Respawning prey.</b> Prevents softlocks where all prey are gone, but removes scarcity. If prey run out, the session could end unwinnable; the test should check for that.<br><b>Increase the goal now.</b> Pointless without human data.</p>",
 "<p><b>Size S</b> (numbers only). Risk: if all prey flee out of reach, the session may become unwinnable. I will add a rule to the test sheet to watch for it.</p>"),

("D6","D",False,"Population targets",
 "How many entities of each kind per cave?",
 "Currently 3 prey, 1 predator, 2 to 3 ambient sound sources. This was chosen for the original cave size, not tested with humans.",
 "<p>Keep the numbers until the first human test. When ambient fauna exists (D1), add 2 to 4 per cave, scaled by cave size. <b>I need from you:</b> your preferred feel. Is the cave sparse and lonely, or lively? A single sentence is enough.</p>",
 "<p>Numbers are the cheapest thing to change, so it is better to decide by feel than to over-plan.</p>",
 "<p><b>Decide a full spawn table now.</b> Extra planning for numbers likely to change.</p>",
 "<p><b>Size S</b>.</p>"),

("D7","D",False,"Data-driven entities",
 "Define each entity type (speeds, hearing range, sound signature, health) in data files rather than in code?",
 "Game numbers already live in one tuning resource file, but entity-specific values (such as creature sounds and detection radii) are partly in code.",
 "<p>One resource file per entity type, loaded by the Creature base (D2). Adding a creature then means writing a small file with its numbers and, only if it behaves differently, a short decision script. Designers (you) could tune values without touching code.</p>",
 "<p>It keeps tuning fast during human testing: you can try a quieter predator without a rebuild or my help.</p>",
 "<p><b>Keep values in code.</b> Fewer files, slower tuning.</p>",
 "<p><b>Size M</b>, done together with D2.</p>"),

# ---------------------------------------------------------------- E
("E1","E",False,"Reading smooth terrain",
 "Keep the current contour-line rendering for smooth rock?",
 "The generated cave has smooth surfaces with few sharp creases, so the pulse effect that draws edges showed almost nothing. I added contour lines (rings at fixed distances) so shape is visible. Nobody outside this team has judged whether it is readable in motion.",
 "<p>Keep it as is. At the first human test, watch whether testers understand the cave shape and whether the rings help or distract. Change it only on that evidence: possible adjustments are ring spacing, brightness, or fading with distance.</p>",
 "<p>Visual design by opinion is expensive; one observed test is cheaper and more convincing.</p>",
 "<p><b>Redesign the visual language now.</b> Risky and unsupported by data.<br><b>Revert to creases only.</b> Makes the generated cave nearly invisible.</p>",
 "<p><b>Size S</b> to keep and observe.</p>"),

("E2","E",False,"Audio source",
 "Keep the generated placeholder sounds, or move to recorded sound assets?",
 "Sounds are produced in code. They are functional and distinguishable but not rich. Sound is the main way players understand the world.",
 "<p>Keep placeholder sounds through Digging v1. After the first test shows which sounds players rely on most, commission or source recordings for those first (footsteps, predator, scrape) rather than for everything.</p>",
 "<p>Good audio is the single biggest quality jump for this game, but it is also the thing most likely to change after testing. Replacing the right sounds is cheaper than replacing all.</p>",
 "<p><b>Replace all sounds now.</b> High cost, high chance of waste.<br><b>Never replace.</b> Leaves the game sounding like a prototype.</p>",
 "<p><b>Size S</b> to keep; later <b>M</b>, plus cost of assets or a sound designer if you choose that.</p>"),

("E3","E",False,"Settings",
 "Which settings must exist for a tester?",
 "Mouse sensitivity is fixed in the tuning file and volume is not adjustable in the game. The F2 HUD can be toggled.",
 "<p>A settings panel reachable from the main menu and the pause overlay with: mouse sensitivity, master volume, field of view, show or hide HUD hints, and a screen mode toggle (windowed, fullscreen). Saved to a small local file and loaded at start.</p>",
 "<p>Players differ widely in sensitivity and screen setups; without these, early feedback is dominated by comfort complaints instead of game design.</p>",
 "<p><b>Skip until later.</b> Saves a day, costs bad feedback.<br><b>Full rebinding of keys.</b> Valuable eventually, large for now.</p>",
 "<p><b>Size S</b> to <b>M</b>. Low risk.</p>"),

("E4","E",False,"Accessibility",
 "Plan for players who cannot hear well?",
 "The game relies on hearing, plus a visual pulse effect that shows some of what sound reveals.",
 "<p>Not in the next three milestones. Record it as a known gap in the README, and when digging and creatures are stable, consider visual indicators for loud sounds (an edge flash showing direction and intensity) as an optional setting.</p>",
 "<p>It is important, but doing it well depends on the sound set being stable. Doing it now would be redone.</p>",
 "<p><b>Add it now.</b> Right in spirit, but premature.</p>",
 "<p><b>Size S</b> to note, <b>M</b> later.</p>"),

# ---------------------------------------------------------------- F
("F1","F",False,"Tests",
 "Keep automated tests as the gate for every release, and extend them with each feature?",
 "Today: 85 unit and gameplay checks, 53 terrain checks, a two-process network test, a terrain sync test, bot sessions on both caves, and measurement probes for camera smoothness.",
 "<p>Every milestone adds its own tests before it is called done:</p>"
 "<ul><li><b>Session Flow:</b> automated run launch to lobby to play to end to lobby, solo and with two peers, twice in a row (checks leftover state).</li>"
 "<li><b>Digging foundations:</b> dig on host, verify guest tunnel and checksum match; nav graph updates; a creature walks through a new tunnel.</li>"
 "<li><b>Digging v1:</b> two simultaneous digs combine; hard rock refuses; the real player capsule, camera and crawl pass through a 0.9 m tunnel (a ray is not enough).</li>"
 "<li><b>Always:</b> the existing suites and both bot sessions must pass before a release.</li></ul>",
 "<p>You are the only tester until the human sessions, so automated tests are what keep new work from breaking old work. The lead has also asked for evidence on specific points (the 0.9 m tunnel).</p>",
 "<p><b>Test manually only.</b> Does not scale and is exactly what the jitter and stuck-bot bugs showed to be slow.</p>",
 "<p><b>Size M</b> across the roadmap. Risk: tests are slow (a bot session can take minutes); that is acceptable.</p>"),

("F2","F",False,"Code structure",
 "Split the session rules out of the HUD script?",
 "One script (<code>start_chamber.gd</code>) currently draws the HUD, runs the deposit logic and decides won and lost. The lobby and end screen both need to read and set those rules.",
 "<p>Before Session Flow, split it into a <b>session-state</b> script (host authoritative: food count, won or lost, the Menu to Lobby to Playing to Ended state, results) and a thin <b>HUD</b> script that only displays it. Network messages carry the session state to the guest.</p>",
 "<p>Building the lobby and end screen on top of a combined script would multiply the tangle. Splitting first is cheaper than untangling later.</p>",
 "<p><b>Add the lobby inside the existing script.</b> Faster now, harder later.</p>",
 "<p><b>Size S</b> to <b>M</b>. Risk: HUD regression; covered by the solo suite and bot sessions.</p>"),

("F3","F",False,"Reporting rhythm",
 "Keep one PDF report to the lead per milestone, and tag a release?",
 "Reports 1 to 5, an excavation proposal and an observer sheet have been delivered, each with a tagged release and tester zip.",
 "<p>Same rhythm: each milestone ends with a short PDF (what changed, tests run, measurements, screenshots, open risks) and a tagged release with a tester zip. Reports stay short; the plan decisions are summarised in two lines, not re-explained.</p>",
 "<p>The lead reviews each report and gave direction from them; the rhythm works.</p>",
 "<p><b>Report more often.</b> More overhead.<br><b>Report less often.</b> Gives the lead less chance to redirect early.</p>",
 "<p><b>Size S</b> each.</p>"),

# ---------------------------------------------------------------- G
("G1","G",True,"M1: Session Flow",
 "Build the lobby, end screen, pause overlay, settings and the session-state split; then run the first human test.",
 "Described in sections A, B, E3 and F2.",
 "<p>Order inside the milestone: (1) split session rules from the HUD (F2); (2) session state and Back to lobby with a clean reset (B5); (3) lobby (B1, B3); (4) end conditions and disconnects (B4, B7); (5) pause overlay and settings (B6, E3); (6) automated flow tests (F1); (7) tester zip and observer sheet update; (8) Report 6.</p>",
 "<p>This ordering builds the foundation first (state and reset) and the visible parts last, so each step can be tested before the next.</p>",
 "<p><b>Do the lobby UI first.</b> Visible quickly, but built on a state model that does not exist yet.</p>",
 "<p><b>Size M</b> overall. Gate: all suites pass, flow tests pass on both caves, two-peer run completes twice in a row.</p>"),

("G2","G",True,"M2: Digging foundations",
 "Connect the edit sync into the generated cave, move creatures onto the 3D navigation graph, build the shared Creature base, and run a real-capsule tunnel test.",
 "Covers C5, C6, D2, D7, and the first part of F1's digging tests. No player-visible change except that creatures move more naturally on slopes.",
 "<p>Order: (1) creature base and data files with tests (D2, D7); (2) creatures onto the navigation graph, prey first, then predator (C6); (3) connect the edit sync (C5); (4) a scripted tunnel is carved by a test, creatures path through it, the guest checksum matches; (5) the real player capsule, camera and crawl pass a 0.9 m tunnel; (6) bot sessions on both caves.</p>",
 "<p>All of this is invisible plumbing. Doing it as a separate milestone keeps the digging mechanic itself small and lets the lead see evidence that the foundations are sound.</p>",
 "<p><b>Do it inside the digging milestone.</b> One bigger milestone; harder to review and test.</p>",
 "<p><b>Size L</b>, the largest milestone. Risk: creature regressions; mitigated by testing first on prey, then predator.</p>"),

("G3","G",True,"M3: Digging v1",
 "Claw digging with sounds, particles, vibration, lobby toggle, and tuning, then the second human test.",
 "Covers C1 to C4, C9.",
 "<p>Order: (1) dig control and brush with the slope clamp (C1, C2); (2) hard-rock refusal; (3) sounds, particles and ground vibration (C4); (4) noise cost tuning (C3); (5) lobby toggle, off by default (B1); (6) performance probe (C9); (7) tester build and observer sheet; (8) Report 7.</p>",
 "<p>Each step can be observed on its own, and the noise cost is added before the first human sees digging so they experience the intended risk.</p>",
 "<p><b>Ship digging with no sound at first.</b> Misleads the test: digging would feel risk-free.</p>",
 "<p><b>Size M</b>. Gate: performance budget met, two-peer digging test passes, hard rock cannot be dug.</p>"),

("G4","G",False,"M4: Entity framework content",
 "Ambient fauna, throwable stones, and a first look at population tuning, built on the Creature base.",
 "Covers D1, D5, D6.",
 "<p>Order: (1) ambient fauna using the Creature base and a data file each; (2) throwable stones that make a noise where they land; (3) population targets from human data; (4) Report 8. A second predator and burrowing creatures wait for evidence from test 2.</p>",
 "<p>Content built on a validated base and informed by human feedback is much more likely to be kept.</p>",
 "<p><b>Build content before digging.</b> Gives variety earlier but the digging changes how all entities behave.</p>",
 "<p><b>Size M</b>.</p>"),
]
