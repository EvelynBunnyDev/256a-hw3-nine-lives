//-----------------------------------------------------------------------------
// name: instruments.ck
// desc: the cats' voices. every sound is synthesized (no samples).
//       Harmony:    key of F, a 4-bar future-bass progression, and a mapping
//                   from "paw height" (scale degree) to a MIDI note that is
//                   always diatonic to the chord underneath. you can't play a
//                   wrong note, only a less interesting one.
//       Instrument: base Chugraph. .env is the amp envelope; the cat's eyes
//                   read env.value() so the glow decays exactly with the sound.
//       Kick Hat Clap Bass SuperSaw Mew Chip Rhodes Purr Bell Sleigh: one per cat.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------

@import "util.ck"

// harmony ---------------------------------------------------------------------
// the shared chord chart. chords are stored as a root *index into the F scale*
// rather than a MIDI note, so every note derived from them (bass, voicings,
// melodies) is counted in scale steps and can't fall outside the key.
public class Harmony
{
    // F major and F minor (minor is for the borrowed iv at dawn)
    // semitone offsets from F for scale steps 0..6
    [0, 2, 4, 5, 7, 9, 11] @=> int MAJ[];
    [0, 2, 3, 5, 7, 8, 10] @=> int MIN[];
    65 => int F4;       // MIDI 65 = F4, the tonic (callers pass octaves directly)

    // 4 chords per phrase: root as a scale index + which scale
    int root[4];
    int minor[4];
    "" => string names;     // chord names for the on-screen label

    // the night: IVmaj9 V9 iii9 vi9 (Bb C Am Dm), all add9 stacks
    0 => int prog;      // 0 = the nine lives set, 1 = the second set, 2 = carols (I I IV V)
    // load the night progression for the current prog into root / minor.
    // roots are scale indices: 0 = F, 2 = A, 3 = Bb, 4 = C, 5 = D.
    fun void night()
    {
        if( prog == 2 )   // F F Bb C: plain, so a written melody sits on top
        {
            0 => root[0]; 0 => root[1]; 3 => root[2]; 4 => root[3];
            for( 0 => int i; i < 4; i++ ) 0 => minor[i];
            "F  F  Bb  C" => names;
            return;
        }
        if( prog == 1 )   // vi9 IVmaj9 Imaj9 V9 (Dm Bb F C)
        {
            5 => root[0]; 3 => root[1]; 0 => root[2]; 4 => root[3];
            for( 0 => int i; i < 4; i++ ) 0 => minor[i];
            "Dm9  Bbmaj9  Fmaj9  C9" => names;
            return;
        }
        3 => root[0]; 4 => root[1]; 2 => root[2]; 5 => root[3];
        for( 0 => int i; i < 4; i++ ) 0 => minor[i];
        "Bbmaj9  C9  Am9  Dm9" => names;
    }
    // dawn: Imaj7 IVmaj7 iv (borrowed, the wistful one) I.
    // the iv is the same Bb root as chord 2, but minor[2] = 1 makes every
    // note on it come from F minor, so D and A drop to Db and Ab: the darkening.
    fun void dawn()
    {
        if( prog == 2 ) { 0 => root[0]; 3 => root[1]; 0 => root[2]; 4 => root[3]; for( 0 => int i; i < 4; i++ ) 0 => minor[i]; "F  Bb  F  C" => names; return; }
        0 => root[0]; 3 => root[1]; 3 => root[2]; 0 => root[3];
        0 => minor[0]; 0 => minor[1]; 1 => minor[2]; 0 => minor[3];
        "Fmaj7  Bbmaj7  Bbm6  F" => names;
    }

    // which of the 4 chords is under this bar (one chord per bar, looping)
    fun int chordAt( int bar ) { return bar % 4; }
    // absolute mode: degree d of F major, ignoring the chord (for written melodies).
    // d is 1-based (1 = F); degrees past 7 climb into the next octave.
    fun int absNote( int d, int tonic ) { Math.max( 0, d - 1 ) $ int => int k; return tonic + MAJ[k % 7] + 12 * (k / 7); }

    // k-th note of the chord's scale, counted from F at octave base `tonic`.
    // k % 7 picks the scale step, k / 7 the octave.
    fun int scaleNote( int chord, int k, int tonic )
    {
        // negative k would give a negative % and index out of the array
        if( k < 0 ) 0 => k;
        MAJ @=> int s[];
        if( minor[chord] ) MIN @=> s;
        return tonic + s[k % 7] + 12 * (k / 7);
    }
    // degree d (1 = chord root) above the chord, in the octave of `tonic`.
    // this is the "paw height" mapping: odd degrees (1 3 5 7) are chord tones,
    // even ones are the colour notes between them, all inside the key.
    fun int note( int chord, int d, int tonic )
    {
        return scaleNote( chord, root[chord] + d - 1, tonic );
    }
    // 5-note stacked-thirds voicing (1 3 5 7 9) around middle C.
    // i = 0..4; every other scale step from the root, built up from F3 (53).
    fun int voicing( int chord, int i )
    {
        return scaleNote( chord, root[chord] + 2 * i, 53 );
    }
}

// base class --------------------------------------------------------------------
// what every stepped cat voice shares. subclasses override play(); the
// sequencer sporks play() once per lit cell, so a note can take as long as it
// likes (pitch sweeps, arps) without holding up the clock.
public class Instrument extends Chugraph
{
    ADSR env;           // amp envelope (also the light source for the eyes)
    0.0 => float wobble;// catnip: pitch wobble depth in semitones
    0 => int lush;      // the drop: open filters, wider voicings
    // mouth shape for singers (graphics read these): jaw = how open, lips = how spread
    0.0 => float jaw;
    0.5 => float lips;
    0 => int absolute;  // 1: values are degrees of F major, not of the chord

    // v = cell value (velocity or degree), chord = current chord index,
    // stepLen = one 16th step at the current tempo. empty here, overridden.
    fun void play( int v, Harmony h, int chord, dur stepLen ) { }
    // 0..1 how loud am i right now (graphics read this).
    // reading the envelope, not an rms follower, means zero lag and no
    // smoothing: the eyes light and fade in step with the note.
    fun float level() { return env.value(); }
    // semitone wobble shared by melodic voices while catnip is on.
    // 5.5 Hz vibrato; t0 is the note's start so each note's wobble begins at
    // zero instead of mid-swing.
    fun float wob( time t0 )
    {
        if( wobble <= 0 ) return 0.0;
        return wobble * Math.sin( 2 * pi * 5.5 * ((now - t0) / second) );
    }
}

// kick: big orange tabby. sine with a fast pitch drop + a ~3 ms click ------------
public class Kick extends Instrument
{
    SinOsc s => env => outlet;
    // high-passed noise blip on the attack: the beater, so the kick still
    // reads on laptop speakers that can't reproduce 45 Hz
    Noise n => HPF nh => ADSR click => outlet;
    nh.freq( 3000 ); click.set( 0.5::ms, 3::ms, 0, 1::ms ); n.gain( 0.25 );
    env.set( 1::ms, 260::ms, 0.0, 20::ms );
    0 => int id;        // note counter; a newer hit ends the older sweep

    // fire one kick; v (velocity) only sets loudness
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        // each play takes a ticket; if another kick starts before this
        // sweep ends, id moves on and this loop exits instead of both
        // shreds writing s.freq at once
        ++id => int me_id;
        (0.45 + 0.15 * v) => s.gain;
        env.keyOn(); click.keyOn();
        now => time t0;
        // pitch falls 160 -> 45 Hz (exponential, ~14 ms time constant).
        // after 120 ms it's within a hair of 45, so the loop stops and the
        // amp envelope carries the tail
        while( now - t0 < 120::ms && id == me_id )
        {
            (now - t0) / 1::ms => float tms;
            45 + 115 * Math.exp( -tms / 14.0 ) => s.freq;
            1::ms => now;
        }
    }
}

// hat: the tiny kitten. noise through a high-pass, v = loudness, 4 = open hat ---
public class Hat extends Instrument
{
    Noise n => HPF f => env => outlet;
    f.freq( 8500 ); f.Q( 0.9 );
    // decay time is the open/closed switch: 170 ms rings open, closed hats
    // get 33..49 ms and grow slightly longer as they get louder
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        (0.06 + 0.07 * v) => n.gain;
        if( v >= 4 ) env.set( 1::ms, 170::ms, 0, 30::ms );
        else env.set( 1::ms, (25 + 8 * v)::ms, 0, 10::ms );
        env.keyOn();
    }
}

// clap: the tuxedo. three noise bursts + a short tonal body ---------------------
public class Clap extends Instrument
{
    // band-passed noise around 1.3 kHz is the "slap"; the 185 Hz sine under
    // it adds the thump of palms so it isn't just hiss
    Noise n => BPF f => env => outlet;
    SinOsc body => ADSR be => outlet;
    f.freq( 1300 ); f.Q( 1.4 ); body.freq( 185 ); body.gain( 0.25 );
    be.set( 1::ms, 40::ms, 0, 10::ms );
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        (0.25 + 0.12 * v) => n.gain;
        env.set( 0.5::ms, 9::ms, 0.25, 5::ms );
        // the "clap" is a few hands landing almost together
        // (three 9 ms flams, 10 ms apart)
        repeat( 3 ) { env.keyOn(); 9::ms => now; env.keyOff(); 1::ms => now; }
        // then the room: one longer 190 ms noise decay plus the body
        env.set( 0.5::ms, 190::ms, 0, 20::ms );
        env.keyOn(); be.keyOn();
    }
}

// bass: the black cat. saw + square sub, filter envelope, wobble in the drop ---
public class Bass extends Instrument
{
    SawOsc a => LPF f => env => outlet;
    SqrOsc sub => f;
    // Q 2.2 gives the cutoff a little resonant bump, the "wow" in the sweep
    a.gain( 0.32 ); sub.gain( 0.22 ); f.Q( 2.2 );
    env.set( 4::ms, 120::ms, 0.75, 70::ms );
    0 => int id;        // monophonic: a new note takes over the filter loop
    // v = scale degree above the chord root; each note lasts two 16th steps
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        Std.mtof( h.note( chord, v, 29 ) ) => float hz;   // F1 octave
        hz => a.freq; hz * 0.5 => sub.freq;     // square one octave below
        env.keyOn();
        now => time t0;
        stepLen * 2 => dur len;
        // the filter is driven by hand every 2 ms (no filter envelope ugen)
        while( now - t0 < len && id == me_id )
        {
            (now - t0) / second => float t;
            float cut;
            // cos period = stepLen * 2 = one 8th note, so the wobble locks
            // to the tempo; sweeps 250 Hz .. 2850 Hz
            if( lush )   // the drop: an 8th-note wobble (LFO on the filter)
                250 + 2600 * (0.5 + 0.5 * Math.cos( 2 * pi * t / (stepLen * 2 / second) )) => cut;
            else
                // plucky: cutoff starts at 2420 Hz and decays to 220 Hz,
                // 70 ms time constant
                220 + 2200 * Math.exp( -t / 0.07 ) => cut;
            cut => f.freq;
            // catnip wobble on the saw only; the sub stays put so the
            // low end doesn't go seasick
            Std.mtof( Std.ftom( hz ) + wob( t0 ) ) => a.freq;
            2::ms => now;
        }
        // only release if no newer note has taken over, or we'd cut it off
        if( id == me_id ) env.keyOff();
    }
}

// one supersaw note: 7 detuned saws ---------------------------------------------
// the classic trance / future-bass pad trick: slightly mistuned copies beat
// against each other and smear into one wide, shimmering tone.
public class SawStack extends Chugraph
{
    7 => int N;
    SawOsc s[N];
    14.0 => float detune;   // cents between neighbours
    // gain 0.9 / N keeps the summed stack near 0.9 whatever N is.
    // random start phases: if all seven began in phase the onset would be
    // one big 7x spike and a phasey sweep as they drift apart.
    for( 0 => int i; i < N; i++ ) { s[i] => outlet; (0.9 / N) => s[i].gain; Math.random2f( 0, 1 ) => s[i].phase; }
    // set the stack's centre pitch. saws spread symmetrically around hz:
    // offsets -3..+3 times detune, so +-42 cents at the edges
    fun void freq( float hz )
    {
        for( 0 => int i; i < N; i++ )
            hz * Math.pow( 2.0, ((i - (N - 1) / 2.0) * detune) / 1200.0 ) => s[i].freq;
    }
}

// chords: the white fluffy cat. 5-voice supersaw, through the sidechain pump ----
// v: 1 = stab, 2 = held, 3 = stab an octave up, 4 = slow swell
// 5 voices x 7 saws = 35 oscillators for one chord, all through one filter.
public class SuperSaw extends Instrument
{
    5 => int V;
    SawStack voice[V];
    LPF f => env => outlet;
    for( 0 => int i; i < V; i++ ) { voice[i] => f; 0.16 => voice[i].gain; }
    f.Q( 0.8 );
    0 => int id;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        0 => int oct; if( v == 3 ) 12 => oct;
        int notes[V];
        for( 0 => int i; i < V; i++ ) h.voicing( chord, i ) + oct => notes[i];
        // v picks the envelope shape and how long the key is held:
        // stab = 1 step, held = 3 steps, swell = 3-step attack, 5-step hold
        dur hold;
        if( v == 1 || v == 3 ) { env.set( 3::ms, 150::ms, 0.35, 160::ms ); stepLen => hold; }
        else if( v == 2 )      { env.set( 6::ms, 300::ms, 0.7, 260::ms );  stepLen * 3 => hold; }
        else                   { env.set( stepLen * 3, 200::ms, 0.8, 400::ms ); stepLen * 5 => hold; }
        // in the drop every chord is cut to 1.5 steps so the sidechain pump
        // has gaps to breathe into
        if( lush ) { stepLen * 1.5 => hold; }
        env.keyOn();
        now => time t0;
        while( now - t0 < hold && id == me_id )
        {
            (now - t0) / second => float t;
            wob( t0 ) => float w;
            for( 0 => int i; i < V; i++ ) voice[i].freq( Std.mtof( notes[i] + w ) );
            // cutoff = base 2.6 kHz, +6.4 kHz wide open in the drop, plus a
            // 2.5 kHz brightness blip at the attack that fades in ~120 ms
            2600 + 6400 * lush + 2500 * Math.exp( -t / 0.12 ) => f.freq;
            2::ms => now;
        }
        if( id == me_id ) env.keyOff();
    }
}

// mew: the siamese. a sung "meow": saw through two moving formants --------------
// pitch scoops up into the note and falls off at the end, vowel i -> a -> u.
// formants are the resonances of the mouth; sliding the first two (F1, F2)
// between vowel targets is what turns a buzzy saw into something voice-like.
public class Mew extends Instrument
{
    // two resonant band-passes in parallel, one per formant, summed into env
    SawOsc src => ResonZ f1 => env => outlet;
    src => ResonZ f2 => env;
    // a little noise through F2 only: breathiness, like air past the lips
    Noise breath => f2; breath.gain( 0.02 );
    // F2 narrower (Q 9) than F1 (Q 6), roughly like a real vocal tract
    f1.Q( 6 ); f2.Q( 9 ); src.gain( 0.55 );
    env.set( 12::ms, 80::ms, 0.7, 90::ms );
    0 => int id;
    // v = degree above the chord (or of F major in absolute mode).
    // every meow is a fixed 280 ms gesture regardless of tempo.
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        h.note( chord, v, 65 ) => int n;            // F4 octave
        if( absolute ) h.absNote( v, 65 ) => n;
        env.keyOn();
        now => time t0;
        280::ms => dur len;
        while( now - t0 < len && id == me_id )
        {
            (now - t0) / len => float p;            // 0..1 through the meow
            // scoop up 2 semis in the first 15%, fall 3 semis in the last 30%
            // (the fall is quadratic, so it starts gently then drops away)
            0.0 => float bend;
            if( p < 0.15 ) -2.0 * (1 - p / 0.15) => bend;
            else if( p > 0.7 ) -3.0 * ((p - 0.7) / 0.3) * ((p - 0.7) / 0.3) => bend;
            Std.mtof( n + bend + wob( t0 ) ) => src.freq;
            // vowel: i (300/2300) -> a (800/1250) -> u (350/700)
            // i -> a over the first 40%, then a -> u for the rest
            if( p < 0.4 ) { 300 + 500 * (p / 0.4) => f1.freq; 2300 - 1050 * (p / 0.4) => f2.freq; }
            else          { 800 - 450 * ((p - 0.4) / 0.6) => f1.freq; 1250 - 550 * ((p - 0.4) / 0.6) => f2.freq; }
            // release from 75% so the tail fades out under the pitch fall
            if( p > 0.75 ) env.keyOff();
            // the mouth follows the vowel: F1 ~ how far the jaw drops, F2 ~ how wide the lips spread
            // (F1 300..800 Hz -> jaw ~0.1..1, F2 700..2300 Hz -> lips ~0..1)
            Ease.clamp( (f1.freq() - 250) / 550.0, 0, 1 ) => jaw;
            Ease.clamp( (f2.freq() - 650) / 1650.0, 0, 1 ) => lips;
            2::ms => now;
        }
        // close the mouth, unless a newer meow already owns it
        if( id == me_id ) { 0 => jaw; }
    }
}

// chip: the 8-bit cat (a nod to Worlds). square-wave arpeggio of the chord ------
// v picks the arp shape: 1 up, 2 down, 3 up-down, 4 octave jumps
public class Chip extends Instrument
{
    // 25% duty pulse: thinner and nasal like an old console channel,
    // where a 50% square would sound hollow
    PulseOsc p => env => outlet;
    p.width( 0.25 ); p.gain( 0.16 );
    env.set( 1::ms, 30::ms, 0.6, 15::ms );
    0 => int id;
    // plays four arp notes inside one 16th step (each stepLen / 4 long)
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        // indices into the chord voicing; 4 is a stand-in for "root, an
        // octave higher still"
        int seq[4];
        if( v == 1 )      [0, 1, 2, 3] @=> seq;
        else if( v == 2 ) [3, 2, 1, 0] @=> seq;
        else if( v == 3 ) [0, 2, 1, 3] @=> seq;
        else              [0, 4, 1, 4] @=> seq;
        now => time t0;
        for( 0 => int i; i < 4 && id == me_id; i++ )
        {
            // arp sits an octave above the pad voicing so it doesn't mud it up
            int n;
            if( seq[i] == 4 ) h.voicing( chord, 0 ) + 24 => n;
            else h.voicing( chord, seq[i] ) + 12 => n;
            // 3 ms an octave up before each note: the chiptune pitch blip
            // that fakes a sharp attack on a plain square wave
            Std.mtof( n + 12 + wob( t0 ) ) => p.freq;      // a little blip up...
            env.keyOn();
            3::ms => now;
            Std.mtof( n + wob( t0 ) ) => p.freq;           // ...then the note
            stepLen / 4 - 3::ms => now;
        }
        if( id == me_id ) env.keyOff();
    }
}

// rhodes: the old cat's piano at dawn. 4 STK Rhodey voices, round robin --------
// each note rings for 3 steps, often longer than the gap to the next one,
// so a single voice would choke its own tail. rotating through 4 lets them overlap.
public class Rhodes extends Instrument
{
    4 => int V;
    Rhodey r[V];
    for( 0 => int i; i < V; i++ ) { r[i] => outlet; 0.35 => r[i].gain; }
    // a silent envelope just so the eyes have something real to follow.
    // Rhodey has its own internal envelope we can't read, so this ADSR
    // mirrors it. it goes to blackhole because an unconnected ugen never
    // computes, and env.value() would stay frozen.
    Impulse dummy => env => blackhole;
    env.set( 2::ms, 600::ms, 0, 100::ms );
    0 => int next;      // which voice plays the next note
    // v = degree above the chord root; blocks for 3 steps, then releases
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        h.note( chord, v, 53 ) => int n;            // F3 octave
        r[next] @=> Rhodey voice;
        (next + 1) % V => next;
        Std.mtof( n ) => voice.freq;
        voice.noteOn( 0.55 );
        env.keyOn();
        stepLen * 3 => now;
        voice.noteOff( 0.5 );
    }
}

// purr: not stepped. low noise, amplitude-modulated at ~24 Hz (a real purr is
// 25 to 150 Hz; we sit at the slow, sleepy end). faded in by the mixer at dawn.
// it extends Chugraph, not Instrument: it has no notes, it just runs.
public class Purr extends Chugraph
{
    Noise n => LPF f => Gain am => outlet;
    // shape = 0.5 sin + 0.5 dc, a modulator that swings 0..1 and never
    // goes negative (negative would flip the noise, not silence it)
    SinOsc lfo => Gain shape => am;
    Step dc => shape;
    am.op( 3 );                 // multiply: noise * (0.5 + 0.5 sin)
    // 160 Hz low-pass leaves only the rumble you feel in a cat's chest
    f.freq( 160 ); f.Q( 1.5 ); n.gain( 0.9 );
    lfo.freq( 24 ); lfo.gain( 0.5 ); dc.next( 0.5 );
    // slow breathing on top: purrs come in breaths.
    // half a sine over 200 x 10 ms = one 2 s swell, gain 0.6 -> 1 -> 0.6, forever
    fun void breathe()
    {
        while( true )
        {
            for( 0 => int i; i < 200; i++ )
            {
                0.6 + 0.4 * Math.sin( pi * i / 200.0 ) => n.gain;
                10::ms => now;
            }
        }
    }
    // sporked from the class body, so breathing starts the moment a Purr is made
    spork ~ breathe();
}

// bell: a glockenspiel / music box. four inharmonic sine partials (1, 2.76, 5.4, 8.93:
// the ratios of a struck bar), each decaying faster the higher it is. no samples.
// additive synthesis: one sine + one envelope per partial. the non-integer
// ratios are what make it sound struck metal rather than an organ.
public class Bell extends Instrument
{
    4 => int P;
    SinOsc p[P]; ADSR e[P];
    [1.0, 2.76, 5.40, 8.93] @=> float ratio[];
    [1.0, 0.45, 0.22, 0.10] @=> float amp[];    // upper partials quieter
    Impulse dummy => env => blackhole;      // the eyes follow this
    for( 0 => int i; i < P; i++ ) { p[i] => e[i] => outlet; amp[i] * 0.3 => p[i].gain; }
    77 => int tonic;                        // F5: glockenspiels sound high
    900.0 => float decayMs;                 // fundamental's ring; the sequencer shortens it for the music box
    // v = degree (of the chord, or of F major in absolute mode)
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        int n;
        if( absolute ) h.absNote( v, tonic ) => n; else h.note( chord, v, tonic ) => n;
        Std.mtof( n ) => float hz;
        for( 0 => int i; i < P; i++ )
        {
            hz * ratio[i] => p[i].freq;
            // decay shrinks by 1 + 1.6 i: 900, ~346, ~214, ~155 ms, so the
            // bright clang dies first and the fundamental hums on
            e[i].set( 1::ms, (decayMs / (1 + 1.6 * i))::ms, 0, 50::ms );
            e[i].keyOn();
        }
        // the eye envelope is 60% of the fundamental's decay: the glow
        // follows what you hear, not the faint end of the tail
        env.set( 1::ms, (decayMs * 0.6)::ms, 0, 50::ms ); env.keyOn();
    }
}

// sleigh bells: a fistful of tiny jingles. short high noise bursts, scattered over
// a few tens of ms, through a resonant band-pass, with a metallic ring on top. v = how hard.
public class Sleigh extends Instrument
{
    Noise n => BPF f => ADSR burst => outlet;
    // two sines at unrelated high pitches (5230 / 7410 Hz): the shared
    // metallic ring under the scattered jingles
    SinOsc r1 => ADSR re => outlet; SinOsc r2 => re;
    f.freq( 7200 ); f.Q( 2.5 ); n.gain( 0.5 );
    r1.freq( 5230 ); r2.freq( 7410 ); r1.gain( 0.025 ); r2.gain( 0.02 );
    burst.set( 0.3::ms, 6::ms, 0, 2::ms );
    re.set( 1::ms, 90::ms, 0, 20::ms );
    env.set( 1::ms, 110::ms, 0, 20::ms );
    Impulse dummy => env => blackhole;      // eye envelope only, see Rhodes
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        env.keyOn(); re.keyOn();
        (0.25 + 0.18 * v) => burst.gain;
        // harder shake = more jingles (4 + 2v, so 6 at v = 1) and louder.
        // each burst gets its own band-pass centre and a random 2..9 ms gap,
        // so no two hits sound alike and none fall on a grid
        repeat( 4 + 2 * v )
        {
            Math.random2f( 6500, 8500 ) => f.freq;
            burst.keyOn();
            Math.random2f( 2, 9 )::ms => now;
        }
    }
}
