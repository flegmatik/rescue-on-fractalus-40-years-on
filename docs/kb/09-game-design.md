# Game Design — Crawford's *The Art of Computer Game Design*

Chris Crawford's *The Art of Computer Game Design* (1984) is the first book to
treat computer games as a design discipline rather than a programming trick. It
was written for the Atari era — its examples are *Eastern Front 1941*,
*Tanktics*, *Legionnaire*, *Excalibur*, *Gossip*, *Scram* and *Energy Czar* —
but its vocabulary is still the one designers use. This file condenses the
book's argument. It is a map, not a substitute: the precepts are Crawford's, the
compression and Atari-specific commentary are mine.

## What a game is

Crawford defines a game as a **closed, formal system that subjectively
represents a subset of reality**. Each word matters:

- **Closed** — the model world is complete and self-sufficient. A well-designed
  game has a rule for every situation the player can reach; a badly designed one
  leaves gaps that turn into arguments.
- **Formal** — the rules are explicit (or, in informal games, deliberately
  loose).
- **System** — the parts interact, often in complex ways.
- **Subjectively represents** — the game is objectively unreal but
  subjectively real to the player. Fantasy is the agent that makes the
  transformation. A game is a *fantasy representation*, not a scientific model.
- **Subset of reality** — no game can include everything without becoming
  life itself. The choice of subset is what gives a game focus.

### The four common factors

| Factor | What it contributes |
|---|---|
| **Representation** | A simplified, stylised model of some slice of experience |
| **Interaction** | The player acts, the system responds, and the player acts again |
| **Conflict** | An active obstacle blocks the player's goal; without it the challenge is a puzzle |
| **Safety** | The consequences are less harsh than in the reality being modelled |

Interaction is the factor that separates games from puzzles and stories. A
puzzle presents a fixed challenge; once its trick is known it is dead. A game
opponent reacts, so the challenge is different each time. A story presents a
fixed sequence of cause and effect; a game offers a **branching tree** of
possible sequences, and the player creates a narrative by choosing at each
branch. Crawford calls the degree of interaction a useful index of "gaminess":
*Pong* is insipid because a bouncing ball cannot express much personality;
bridge is richer because it admits teamwork, deception and cooperation.

Conflict follows from interaction. If the obstacles are passive, the challenge
is a puzzle or an athletic contest; if they actively and purposefully respond,
it is a game. The opponent must be perceived as having a **persona** — at least
the illusion of purposeful reaction — or the game collapses. Violence is common
because it is the most direct expression of conflict, but Crawford insists it is
not essential. Safety is the other side: a game lets the player experience
conflict and danger while excluding their physical consequences. The
dissociation of actions from consequences is a large part of the appeal.

### Simulation versus game

Crawford's sharpest distinction:

> Accuracy is the sine qua non of simulations; clarity the sine qua non of
> games.

A simulation simplifies reluctantly, only because of material or intellectual
limits; a game simplifies deliberately to focus attention on what the designer
thinks matters. A simulation bears the same relation to a game that a technical
drawing bears to a painting. A game is not an inferior simulation — it
suppresses detail to accentuate a broader message. His example is a flight
simulator versus *Red Baron*: the simulator models stalls, rolls and spins; the
game strips them out so the player can concentrate on flying, shooting and
avoiding being shot. The absence is a liability in the simulator and an asset in
the game.

A related spectrum runs **story — game — toy**. A story fixes the sequence; a
game lets the player manipulate facts but fixes the rules; a toy lets the user
manipulate it freely. Games lie between stories and toys in manipulability.

## A taxonomy of computer games

Crawford divides computer games into two broad classes and insists the taxonomy
is only one admissible organising scheme, not a natural law.

### Skill-and-action (S&A) games

Real-time play, heavy graphics and sound, joystick or paddle rather than
keyboard; the primary skills are hand–eye coordination and reaction time.

| Subcategory | Core idea | Crawford's examples |
|---|---|---|
| **Combat** | Direct violent confrontation; position to shoot without being hit | *Star Raiders*, *Spacewar*, *Asteroids*, *Missile Command*, *Space Invaders*, *Battlezone* |
| **Maze** | Navigate a labyrinth, often pursued | *Pac-Man*, *Dodge 'Em*, *Jawbreaker*, *Mouskattack* |
| **Sports** | Model a popular sport | basketball, football, baseball, soccer, tennis, boxing |
| **Paddle** | Intercept or deflect a projectile with a paddle-controlled piece | *Pong*, *Breakout*, *Super Breakout*, *Circus Atari*, *Warlords*, *Avalanche* |
| **Race** | Reach the end of a course, usually against time and hazards | *Downhill*, *Match Racer*, *Night Driver*, *Dog Daze* |
| **Miscellaneous** | Games that resist the other categories | *Donkey Kong*, *Preppie!*, *Apple Panic* |

Two observations from the taxonomy: each category has one archetypal scenario
that spawns imitators, and the first game in a category was seldom the biggest
money-maker (*Combat* led to *Space Invaders*; *Dodge 'Em* prefigured *Pac-Man*;
*Pong* foreshadowed *Super Breakout*). Maze games are revealing because an
intersection is a clean visual picture of a branch point; looping back through
the same intersection changes the options because the pursuers have moved, so a
small maze represents a huge game tree. Race games are often not true games at
all — with no real opponent they are puzzles with a clock.

### Strategy / cognitive games

Thinking rather than motor skill; real-time play is rare; usually longer than
S&A games and almost absent from arcades.

| Subcategory | Core idea | Crawford's examples |
|---|---|---|
| **Adventures** | Explore a complex world, collect tools, overcome static obstacles | *Adventure*, Scott Adams adventures, *Wizard and the Princess*, *Time Zone*, *Deadline* |
| **D&D** | Fantasy role-playing with character traits and combat | *Dungeons and Dragons*, *Temple of Apshai*, *Ali Baba and the Forty Thieves* |
| **War** | Conflict at operational or strategic scale | *Eastern Front 1941*, *Tanktics*, *Computer Bismarck*, *Computer Ambush* |
| **Chance** | Random outcomes, often card or dice games | craps, blackjack |
| **Educational** | Explicit learning goal | *Hangman*, *Hammurabi*, *Lunar Lander*, *Scram*, *Energy Czar*, *Rocky's Boots* |
| **Interpersonal** | Relationships between individuals or groups | *Gossip* and its projected relatives |

Adventures are closer to puzzles than to games: their obstacles are static and,
once solved, stop challenging. D&D games are true games because the opposition
reacts, but the computer versions rarely capture the tabletop's freedom.
Cognitive games are underdeveloped compared with S&A games, which Crawford
regards as an opportunity rather than a compliment to the state of the art.

## The design sequence

Crawford presents this as **suggested work habits, not a formula**. He says he
has never followed it step by step; formal reliance on procedure is hostile to
creativity. The sequence is still the best checklist for what a project must
cover.

### 1. Choose a goal and a topic

A **goal** is the effect the game will have on the player: the fantasies it
supports, the emotions it engenders, what (if anything) the player learns. "Fun"
and "exciting" are not goals. The goal is the criterion you will use at two in
the morning when you must cut one of two desirable features. Choose it honestly,
from your own taste; a goal chosen only to please an audience produces an anemic
game.

A **topic** is the concrete environment through which the goal is realised —
the war between Russia and Germany, combat in space, the Arthurian legends.
Most designers start with a topic and subordinate the goal to it; Crawford calls
that a serious mistake. The goal must govern the topic, not the reverse. A topic
carries associations that can work against the goal (the Arthurian legends, for
example, carry a great deal of martial bragging that conflicts with a game about
leadership).

### 2. Research and preparation

Immerse yourself in the topic. Read everything; study earlier games that touch
the goal or topic; understand the mechanics of the environment well enough to
give the game the texture of the real thing. Commit little to paper and **write
no code**. Crawford gives himself at least three weeks of cogitation before the
design phase, and *Excalibur* took several months. Generate implementation
ideas freely, but do not marry them; a laundry list of must-have features is a
liability.

### 3. Design phase — three structures

The core of the method: create three interdependent structures **simultaneously**
and check every decision against the other two.

**I/O structure.** The language between computer and player. It is the most
constraining of the three and the one Crawford starts with. Output is graphics
and sound; graphics matter more because vision dominates. Graphics exist to
communicate, not to show off — if the game is boring, no amount of graphic
gift-wrapping will fix it. Storyboards are a trap because they are sequential
and games are branching. Input deserves special care: it is the player's
tactile contact with the game. Crawford's example is the ambiguous diagonal in
*Jawbreaker* and *Mouskattack*, which made players believe the joystick was
unresponsive and slam it down in frustration.

The central I/O dilemma is **expressive power versus expressive clarity**: a
rich game wants many meaningful options, but many options seem to demand a
complicated input scheme. The resolution is a clean input structure that yields
many options. Crawford's *Scram* controls an entire nuclear plant with a cursor
and a joystick: move the cursor to equipment, press the button, push up to
increase or down to decrease. His general solution is the **webwork**: start
with a small number of pieces and define a relationship that applies to every
pair. With `N` pieces there are `N*(N-1)` pair relationships — four pieces give
12, eight give 56, sixteen give 240 — so few pieces can generate a rich
structure without an elaborate interface. *Backgammon* is the model: 30 pieces,
26 positions, and almost every piece in range of every other.

**Game structure.** Distil the fantasy into a workable system around a **key
element**: central to the topic, representative or symbolic, manipulable and
understandable. *Eastern Front 1941* extracts movement, because movement
determines dispositions, initiates combat, cuts supply and captures cities.
*Gossip* extracts affinity — statements of feeling — because it is manipulable,
quantifiable and understandable. Manipulability must be expressive (the player
can do what the fantasy requires), concise (no bookkeeping for its own sake) and
focused (the options are closely related; linear scales beat unrelated menus).
Multiple key elements are acceptable if they stay simple or one retains primacy.
The game structure can be more complex than the I/O structure because the player
never sees it directly; *Tanktics* could use a detailed armour-penetration
model as long as its effects were legible.

**Program structure.** The memory map, critical variables, subroutine layout,
interrupt handlers and data. Allocate memory deliberately, or a minor feature
will eat the space a major one needed. Crawford treats this as engineering
hygiene, not design.

### 4. Evaluate the design, and be willing to abort

Ask, in order:

1. **Does the design satisfy the goal?** Will the player experience what you
   intend?
2. **Is the game structure stable?** Can any value run away — money exploding,
   a score with no upper bound? If so, fix the structure; brute-force clamping
   is the last resort.
3. **Are there unintended shortcuts to victory?** Block them, but unobtrusively.
   Crawford's example of bad blocking is *War in the East*: the designers wanted
   the Germans to halt outside Moscow, so they gave them a supply leash short
   enough to jerk them to a stop. The effect was right; the means were obvious
   and false.
4. **Abort or proceed?** Decide *before* programming. Abort if the game no
   longer excites you, if you doubt its success, or if you doubt you can
   implement it. Crawford had explored 30–40 of nearly a hundred ideas at
   length and aborted all but eight at this stage.

### 5. Pre-programming documentation

Commit the design to paper: I/O structure, game structure, program structure,
memory map, flow. Emphasise the player's experience over technical convenience.
Compare the documents with the preliminary program notes and adjust.

### 6. Programming

Crawford calls this the easiest phase: straightforward, tedious, attention to
detail. Games rarely fail because the programmer lacked skill; they fail because
the programmer did not put in the effort, rushed, or did not write in assembly
when assembly was needed. Write the code and debug it.

### 7. Playtesting

Two forms. **Your own** playtesting removes program bugs and many game bugs.
**External** playtesting comes later, on a build free of program bugs, because
showing an incomplete game destroys the testers' objectivity. Choose five or six
testers who know games deeply and whose personalities and tastes you understand;
Crawford has little respect for large consumer panels, who "make lousy
critics." Give them a preliminary manual, do not coach them, let them play for
about a week, then interview them with standard questions. Ask for flaws, not
praise. Reject about 90% of the suggestions — some conflict with the goal, some
do not fit in memory, some are not worth the surgery — and implement the 10%
that are right.

A **nonfatal** flaw is usually a matter of insufficiency or excess: not enough
colour, too many pieces, not enough action, too much computation demanded of the
player. A **fatal** flaw is a fundamental unforeseen conflict between two
important elements; have the courage to discard the game. Patches after
programming can achieve only limited gains. Even serious problems may be
symptoms: *Eastern Front 1941* had too many units, and the eventual solution was
not a smaller map but **zones of control**, which solved the count and enriched
the strategy.

### 8. Polishing and the manual

Polishing runs concurrently with late playtesting and takes weeks. The designer
is sick of the game; the publisher wants it now; the urge to dump it is
overpowering. Resist. Keep testing, tuning and adding tiny embellishments —
once it is out the door it is gone forever. Defer final tuning to the very end,
because tuning one factor disturbs the others.

Write your own manual even if a professional will rewrite it. The attempt shows
you the cleanliness of the design: clumsy features are hard to describe.
Manuals are underrated; they carry static information, support the fantasy, and
clear up misunderstandings.

### 9. Post-mortem

Critics will play without reading the rules, invent technical flaws and
psychoanalyse you. Pay attention only to views shared by three or more
independent critics. The public is another matter: if nobody buys the game, you
lose money and you fail to reach people with your message. One failure is
normal; two in a row is bad; three should force a reconsideration of your
artistic values.

## Design techniques and ideals

### Balancing a solitaire game

The human and the computer are different creatures: human thought is diffuse,
associative and integrative; machine thought is direct, linear and arithmetic.
The game is cast in human territory, so the computer is at a disadvantage.
Crawford lists four balancing techniques:

| Technique | How it works | Cost |
|---|---|---|
| **Vast resources** | Give the computer many stupid opponents, or a few super-powerful ones; the human's intelligence is offset by the computer's material advantage | Easiest to implement, therefore overused |
| **Artificial smarts** | Give the computer specialised intelligence routines — "artificial smarts" rather than AI | Demands great effort; must be reasonable yet unpredictable |
| **Limited information** | Withhold information so the human cannot bring superior processing power to bear; ideally the restriction is natural (send out scouts) | Overuse reduces the game to chance; random gaps are merely frustrating |
| **Pace** | Make the game fast enough that the human has no time to think | Crawford discourages it: speed starves the imagination and produces a one-night stand, not a romance |

The four are used in combination. Most games lean on pace and quantity with
little intelligence or limited information.

For artificial smarts, the useful tools are **point systems** (score every
possible move, with care about dynamic range and the relative weight of
factors), **field analysis** (compute a spatial quantity such as danger =
sum of enemy strength/range, and safety from friendly units, then let a unit
move toward danger if bold or away if timid), **changes to the game structure**
(if a feature cannot be handled well, delete it — *Tanktics* removed concave
lakes rather than teach the AI to escape them), **coordination** (sequential
planning produces traffic jams; the **virtual move** system has every unit plan
against the virtual positions of all units, iterating until the plan converges),
and **transitions among algorithms** (each algorithm has a limited range, and
the switch between them must preserve continuity — *Legionnaire*'s barbarians
charged, decided the attack was unsafe, fled, re-approached and never fought
until the three algorithms were merged into one "advance to attack").

For non-spatial games built on coupled differential equations, keep the system
small; Crawford warns against more than about four coupled equations. Damping
factors must be tuned empirically, and large damping can suppress negative
feedback and let a variable run wild.

### Relationships between opponents

- **Symmetric** — each player has the same strengths and weaknesses. Automatically
  balanced, easy to program, easy to learn; but simple, because any effective
  strategy is available to both sides and victory turns on execution.
- **Asymmetric** — each player has a unique mix of advantages and disadvantages,
  balanced so that equal skill gives equal odds. **Plastic asymmetry** starts
  formally symmetric and lets players choose initial traits under restrictions,
  so an unbalanced result is the player's own doing.
- **Triangularity** — a generalisation of rock–scissors–paper: A beats B, B
  beats C, C beats A, but not necessarily A beats C. A triangular relationship
  permits indirection; a binary relationship forces direct, obvious conflict.
  *Battlezone* is the simple spatial example: the player can chase the saucer
  while the enemy tank chases the player.
- **Actors and indirect relationships** — a third party can be a passive agent,
  a weakly active one, or a full player. An **actor** follows a simple script and
  has no purpose of its own (the *Battlezone* saucer is an actor whose function
  is distraction). Higher indirection: players control actors who fight
  (*Robotwar*), or players each own pieces on both sides so that no one
  identifies with a single combatant (*Battle for Germany*, *Russian Civil
  War*). Indirection is what lets a game address the indirect conflicts of real
  life instead of only direct violence.

### Smooth learning curves

Plot a typical player's score against time spent. The ideal is a curve that
slopes **smoothly and steadily upward**: beginners make some progress,
intermediate players get average scores, experienced players get high scores. A
flat curve means hard to learn; a steep one means easy; a sharp jump means one
trick that, once mastered, masters the game; many jumps mean many tricks; a fall
or plateau midway means contradictory elements confuse the player. A smooth
curve requires the designer to build not one game but a series of related games,
each interesting at its level. Ideally the progression is automatic, bringing in
advanced features as the computer recognises improving play; more often the
player selects a level.

### The illusion of winnability

The game must appear winnable to every player, from beginner to expert, yet
never actually be won or it loses its appeal. Some games achieve the illusion
for experts but intimidate beginners (*Tempest*); the model is *Pac-Man*, which
looks winnable to most players and never quite is. Cleanliness is the most
important factor: a dirty game intimidates beginners with excess detail and the
suspicion of a hidden "gotcha." Analyse why the player fails. If failure looks
like a flaw in the game or controls, the player is angry at an unfair situation.
If failure looks like a personal limitation but the game demands superhuman
performance, the player rejects it as unfair. Only if failure is attributable to
the player's own **correctable errors** will the player keep playing. When the
player fails, the ideal reaction is a gentle "That was a silly mistake!"

## The seven precepts

Crawford's design precepts follow from the computer's strengths (responsiveness,
refereeing, real-time play, intelligent opponent, limited information,
telecommunications) and weaknesses (I/O, single-user orientation, the need to
program).

1. **Go with the grain of the machine.** Work with what the machine does well,
   not against it. His case in point is the hexgrid: natural on paper, awkward on
   a raster display and a joystick. *Eastern Front 1941* used a rectgrid and lost
   nothing essential; the topologically equivalent staggered "brick" rows are
   another compromise. This is not an excuse for lazy programming: the goal is
   maximum performance from the machine, which means choosing problems it can
   solve well.
2. **Don't transplant.** A game designed for another medium is optimised for
   that medium's strengths and weaknesses. Moving it to the computer loses more
   than it gains — the computer craps game is Crawford's example: the mathematics
   is the same, but the ritual of shaking the dice is gone. Every transplanted
   game, however much it gains, loses more in translation.
3. **Design around the I/O.** The computer's calculation is strong; its I/O is
   weak. The primary limitation is not computation but moving information between
   machine and player. A good game structure ruined by a confusing display or a
   clumsy keyboard scheme is a common failure. Crawford contrasts *Eastern Front
   1941*, designed around clean graphics and joystick input, with *Tanktics*,
   designed around its game structure with a cryptic alphanumeric display and
   clumsy keyboard input; the first was acclaimed, the second panned.
4. **Keep it clean.** Artistic unity comes from sticking to the theme and
   avoiding distracting detail. Crawford calls non-contributing factors
   **dirt**; the texture that makes a game feel real is **colour**. Colour is
   bought with a certain amount of dirt, so the designer maximises the
   colour-to-dirt ratio and accepts dirt only as a conscious trade-off. Dirt
   usually appears as rare special-case rules: the narrower a rule's
   application, the dirtier it is. The "humongous heap" school piles on features
   and confuses magnitude with magnificence, intricacy with insight.
5. **Store less and process more.** A computer is an information processor, not
   primarily a storage device. Static data belongs in the manual; the program
   should be full of **active bytes** that do useful things often, not lazy bytes
   that sit idle. A storage-heavy, process-poor game is closer to a story than to
   the ideal game. This is also an interaction argument: a process-intensive
   program is dynamic, plastic, responsive and interactive.
6. **Branch softly.** A **hard branch** is defined by the designer before play;
   a **soft branch** is defined at the instant the branch is encountered. The
   adventure-game troll who lets you pass only if you read the book is a hard
   branch. *Eastern Front 1941* has only four moves per unit — north, south, east,
   west — but their meaning changes with every unit and every turn because all
   units are in motion; that is soft branching. Hard branching is limited by the
   designer's ability to anticipate cases; soft branching handles classes of
   cases through algorithms and variables. It is indirection applied to game
   structure.
7. **Maintain unity of design effort.** Design and programming are both
   difficult and demand painful trade-offs. A team of a nontechnical designer
   and a nonartistic programmer fails because the designer makes unrealistic
   demands and the programmer misses opportunities that appear during
   implementation. Crawford's examples: *Energy Czar* nearly acquired a history
   feature that would not have fit in memory, and *Eastern Front 1941* gained
   monthly tree-colour changes for 24 bytes because the programmer noticed the
   opportunity. The creative process must be unified by one mind; committees are
   useless for creative work. Start with a designer who has artistic flair and a
   feel for people, then teach that person to program.

## Applied to the Atari 8-bit

Crawford's precepts map unusually well onto this machine, because the Atari's
strengths and weaknesses are so sharply defined.

- **Go with the grain.** The Atari is a raster machine with a display list, not
  a framebuffer. Design screens as ANTIC mode lines, not as a bitmap you happen
  to draw; use the display list to mix text and graphics, and use `HSCROL`/
  `VSCROL` for smooth scrolling instead of redrawing. A hexgrid is as awkward
  here as Crawford says; a character grid or a staggered brick layout is cheaper
  and reads better. See [04 — ANTIC](04-antic-graphics.md#display-list-instruction-set).
- **Design around the I/O.** The joystick is the Atari's native input; a
  keyboard-heavy strategy game fights the machine. Read `STICK0–3` once per
  frame and decode the nibble cleanly — do not reproduce the *Jawbreaker*
  diagonal ambiguity. Paddles are excellent for one-dimensional control and
  awful for menus. See [07 — Input](07-input-pia.md#joysticks-stick).
- **Keep it clean.** The Atari has 48K in a stock machine and the display itself
  eats memory. Every special-case rule and every static table competes with the
  screen. A clean design is also a memory strategy.
- **Store less and process more.** A 6502 at 1.79 MHz rewards algorithms over
  lookup tables when the table would be large, and rewards tables over
  recomputation when the table is small. Measure: a 256-byte table costs one
  page, a multiply routine costs cycles every frame. See
  [02 — Idioms](02-assembly-idioms.md#timing-and-optimisation).
- **Branch softly.** The display list is the hardware expression of soft
  branching: a small list of instructions generates a large variety of screens.
  Use the VBI for per-frame state and the DLI for per-line state, and let data
  drive the branches rather than hand-coding every screen. See
  [08 — OS & CIO](08-os-vectors-cio.md#writing-a-vbi).
- **Unity of design effort.** On a 6502 the programmer *is* the designer in a
  very literal sense: the cost of a feature is measured in bytes and cycles, and
  the person writing the code is the only one who can see the cheap
  opportunities. Crawford's 24-byte tree-colour story is the everyday experience
  of Atari development.

## A short reading list inside the book

- Chapters 1–2: definition, four factors, simulation versus game, taxonomy.
- Chapter 3: the computer as game technology, the seven precepts.
- Chapter 4: the design sequence.
- Chapter 5: balancing, artificial smarts, relationships, learning curves,
  winnability.
- Chapter 6: the *Excalibur* development history — useful as a corrective to the
  tidy sequence in Chapter 4.

Related hardware and OS material: [03 — Hardware](03-atari-hardware.md),
[04 — ANTIC](04-antic-graphics.md), [05 — GTIA](05-gtia-player-missile.md),
[06 — POKEY](06-pokey-audio.md), [07 — Input](07-input-pia.md),
[08 — OS & CIO](08-os-vectors-cio.md).
