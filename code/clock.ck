//-----------------------------------------------------------------------------
// name: clock.ck
// desc: Clock: the only source of musical time in nine lives.
//       ticks at 32nd notes (two ticks per 16th step) so "zoomies" can play
//       the drum rows at double speed without touching anything else.
//       everything that makes sound waits on .tick; graphics only *read*
//       .step / .bar / .sub, they never schedule audio.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------

// one shared transport. a single shred advances time and broadcasts events;
// the sequencer waits on them in audio time, while the render loop polls
// sub / step / phase() once per frame. keeping the two worlds apart means a
// slow frame can make the picture stutter but never the beat.
public class Clock
{
    150.0 => float bpm;     // future-bass tempo, drums written half-time
    16 => int steps;        // 16th-note steps per bar
    0 => int sub;           // 0..31, 32nd-note position in the bar
    0 => int step;          // 0..15, 16th-note position (sub / 2)
    0 => int bar;           // bars since the night began
    1 => int playing;       // SPACE toggles
    time lastTick;          // graphics use this to interpolate the playhead
    Event tick;             // every 32nd note
    Event barEvent;         // every downbeat

    // one 32nd note at the current tempo: a quarter-note beat is 60/bpm
    // seconds, and there are eight 32nds per beat. computed on demand so a
    // tempo change takes effect on the very next tick.
    fun dur subDur() { return (60.0 / bpm)::second / 8.0; }
    // one bar: 32 ticks (4/4 in 32nd notes)
    fun dur barDur() { return subDur() * 32; }

    // set the tempo, clamped to 60..200 bpm so no control can push it
    // outside the range the patterns were written for
    fun void setBpm( float b ) { Math.max( 60, Math.min( 200, b ) ) => bpm; }

    // fractional position in the bar, 0..1, for smooth visuals.
    // sub only moves 32 times a bar, which would make the playhead jump at
    // 60 fps; adding how far we are into the current tick fills the gaps.
    fun float phase()
    {
        // paused: no interpolation, so the playhead freezes on its tick
        if( !playing ) return sub / 32.0;
        // clamp at 1: a frame can land after a tick is due but before the
        // clock shred has run, and the playhead must not overshoot
        Math.min( 1, (now - lastTick) / subDur() ) => float f;
        return (sub + f) / 32.0;
    }

    // the clock shred: spork ~ clock.run();
    // never returns. one pass = one 32nd note.
    fun void run()
    {
        while( true )
        {
            if( playing )
            {
                // update state *before* broadcasting so every listener
                // woken by this tick reads the same step and lastTick
                now => lastTick;
                sub / 2 => step;
                if( sub == 0 ) barEvent.broadcast();
                tick.broadcast();
                subDur() => now;
                sub + 1 => sub;
                if( sub >= 32 ) { 0 => sub; bar++; }
            }
            // still advance time while paused: a loop that never yields
            // would hang the whole VM, graphics included
            else subDur() => now;
        }
    }
}
