//-----------------------------------------------------------------------------
// name: clock.ck
// desc: Clock — the only source of musical time in nine lives.
//       ticks at 32nd notes (two ticks per 16th step) so "zoomies" can play
//       the drum rows at double speed without touching anything else.
//       everything that makes sound waits on .tick; graphics only *read*
//       .step / .bar / .sub — they never schedule audio.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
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

    // one 32nd note at the current tempo
    fun dur subDur() { return (60.0 / bpm)::second / 8.0; }
    // one bar
    fun dur barDur() { return subDur() * 32; }

    fun void setBpm( float b ) { Math.max( 60, Math.min( 200, b ) ) => bpm; }

    // fractional position in the bar, 0..1 (for smooth visuals)
    fun float phase()
    {
        if( !playing ) return sub / 32.0;
        Math.min( 1, (now - lastTick) / subDur() ) => float f;
        return (sub + f) / 32.0;
    }

    // the clock shred: spork ~ clock.run();
    fun void run()
    {
        while( true )
        {
            if( playing )
            {
                now => lastTick;
                sub / 2 => step;
                if( sub == 0 ) barEvent.broadcast();
                tick.broadcast();
                subDur() => now;
                sub + 1 => sub;
                if( sub >= 32 ) { 0 => sub; bar++; }
            }
            else subDur() => now;
        }
    }
}
