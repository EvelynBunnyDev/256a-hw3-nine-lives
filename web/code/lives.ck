//-----------------------------------------------------------------------------
// name: lives.ck
// desc: LifeManager: the nine lives. each life is both a mechanic you
//       discover and a section of the song, so the whole thing has an arc:
//
//         1 doors open      one pair of eyes. click the floor.
//         2 someone's awake closed eyes in the dark wake up when clicked
//         3 laser pointer   hold L. a filter sweep the cats chase
//         4 making biscuits hold a cat. it kneads the sidechain
//         5 zoomies         double-click the sky. drums go double-time
//         6 mew choir       type "meow". a siamese sings
//         7 catnip          the plant on the ledge. one crunchy phrase
//         8 the drop        when the moon is full: one bar of only eyes, then
//         9 dawn            the sky warms, cats fall asleep one by one
//
//       acts change only on bar lines (audio time), never mid-bar.
//       hovering the n/9 counter shows a hint for the next locked life.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "sequencer.ck"
@import "world.ck"

// tracks which lives are unlocked and runs the act machine (night, break,
// drop, dawn, morning). input and graphics call unlock / catnip / startDawn
// whenever something happens; the act changes themselves wait for a bar line.
public class LifeManager
{
    Sequencer @ seq; Night @ night; Clock @ clock; Mixer @ mix; Harmony @ harmony; World @ world;
    int unlocked[9];          // 0-based here, 1-based in unlock()
    // names[i] and hints[i] line up with life i + 1
    [ "doors open", "someone's awake", "laser pointer", "making biscuits", "zoomies",
      "mew choir", "catnip", "the drop", "dawn" ] @=> string names[];
    [ "click the floor in front of the cat.",
      "some of the dark has eyes. click them.",
      "the kitten keeps glancing at the L key.",
      "cats like to be held. press and hold one.",
      "the sky is clickable. twice, quickly.",
      "someone answers if you type their name. (what does a cat say?)",
      "the plant on the ledge smells interesting.",
      "wake six cats and let the moon fill. the laser helps.",
      "after the drop, wait. (or press d.)" ] @=> string hints[];
    // who falls asleep at dawn, by track index: chip first, the kick last, so the
    // beat holds the song together until the end (the old cat is handled separately)
    [ 6, 5, 4, 3, 2, 1, 0 ] @=> int sleepOrder[];

    // keep handles to everything the lives touch. setup instead of a constructor
    // because main.ck builds all of these first and hands them in.
    fun void setup( Sequencer s, Night n, Clock c, Mixer m, Harmony h, World w )
    {
        s @=> seq; n @=> night; c @=> clock; m @=> mix; h @=> harmony; w @=> world;
    }

    // how many lives are unlocked, for the n/9 counter
    fun int count() { 0 => int c; for( 0 => int i; i < 9; i++ ) if( unlocked[i] ) c++; return c; }

    // hint for the lowest-numbered locked life (shown when hovering the counter).
    // lives can unlock out of order, so this skips the ones already found.
    fun string nextHint()
    {
        for( 0 => int i; i < 9; i++ ) if( !unlocked[i] ) return hints[i];
        return "all nine. good night.";
    }

    // mark life n found and announce it once. n is 1-based, like the lives.
    // safe to call every frame: repeat calls return early, so input code can
    // just call unlock wherever a mechanic fires without tracking state itself.
    fun void unlock( int n )
    {
        if( unlocked[n - 1] ) return;
        1 => unlocked[n - 1];
        world.say( count() + "/9  " + names[n - 1] );
    }

    // how many of the seven band cats are awake and not dozing. the old cat
    // (track 7) is left out because it only wakes at dawn, so "six cats" for
    // the drop means six of the first seven.
    fun int awakeBand()
    {
        0 => int c;
        for( 0 => int t; t < 7; t++ ) if( seq.tracks[t].awake && !seq.tracks[t].asleep ) c++;
        return c;
    }

    // the drop's big sound: chords and bass open their filters and hold longer
    fun void setLush( int on ) { on => seq.chords.lush; on => seq.bass.lush; }

    // catnip pitch wobble, w in semitones. the bass gets half, since a wide
    // wobble down low turns to mud.
    fun void setWobble( float w )
    {
        w => seq.chords.wobble; w => seq.mew.wobble; w => seq.chip.wobble; w * 0.5 => seq.bass.wobble;
    }

    // life 7, clicked on the plant: crunch (bitcrusher) plus wobble for a phrase.
    // clicking again while it's active does nothing, so it can't be stretched.
    fun void catnip()
    {
        if( night.catnip > 0 ) return;
        // counted down on bar lines by run(), so it lasts the rest of this bar plus three
        4 => night.catnip;
        mix.catnip( 1 ); setWobble( 0.45 );
        unlock( 7 );
    }

    // life 9. called by run() 16 bars after the drop, or by the D key to skip
    // ahead. the guard keeps a second D press from restarting dawn.
    fun void startDawn()
    {
        if( night.state >= Night.DAWN ) return;
        Night.DAWN => night.state; now => night.actStart; 0 => night.dawnBar;
        // dawn chords take over from the next chordAt(); the drop's lush sound and zoomies end
        harmony.dawn(); setLush( 0 ); 0 => night.zoomies;
        if( night.catnip > 0 ) { 0 => night.catnip; mix.catnip( 0 ); setWobble( 0 ); }
        // everything goes warm and soft: a slow low-pass and the old cat's purr
        // only the target: the mixer's filter loop glides there in log frequency
        2200 => mix.cutTarget;
        spork ~ mix.ramp( mix.purrBus, 0.55, clock.barDur() * 4 );
        // the old cat (rhodes) finally wakes up to play the dawn
        seq.tracks[seq.OLD].wake();
        unlock( 9 );
    }

    // fade one cat out over a bar, then stop it. sporked by run(), because the
    // ramp blocks for a whole bar and the act machine can't miss the next bar line.
    fun void fallAsleep( Track tr )
    {
        if( !tr.awake ) return;
        // asleep goes up first so the cat curls up and leaves the band count now,
        // while awake stays on so its notes keep playing as they fade
        1 => tr.asleep;
        mix.ramp( tr.out, 0.0, clock.barDur() );
        0 => tr.awake;
    }

    // TAB: the grader shortcut. everyone up, lives 1..7 unlocked, and the moon
    // at 85% so the drop (life 8) arrives within a few bars instead of minutes
    fun void wakeEveryone()
    {
        for( 0 => int t; t < 7; t++ ) seq.tracks[t].wake();
        for( 1 => int i; i <= 7; i++ ) unlock( i );
        Math.max( night.charge, 0.85 ) => night.charge;
        world.say( "everyone's up. the moon is almost full." );
    }

    // N: a new night (keeps your patterns and the lives already found).
    // undoes everything the drop and dawn changed, then wakes only the kick,
    // the same as the start of the piece.
    fun void newNight()
    {
        Night.NIGHT => night.state; 0 => night.charge; 0 => night.zoomies; 0 => night.catnip;
        harmony.night(); setLush( 0 ); 0 => seq.mew.jaw; setWobble( 0 ); mix.catnip( 0 ); mix.pounce();
        // (mix.pounce snaps the filter back open after dawn's low-pass; jaw 0 closes the siamese's mouth)
        spork ~ mix.ramp( mix.purrBus, 0.0, 2::second );
        for( 0 => int t; t < 8; t++ )
        {
            seq.tracks[t] @=> Track tr;
            // gain back to 1, since fallAsleep left every fader at 0
            0 => tr.asleep; 0 => tr.awake; 1.0 => tr.out.gain;
        }
        1 => seq.tracks[seq.KICK].awake;
        world.say( "another night." );
    }

    // the act machine: spork ~ lives.run(). runs in audio time and only wakes
    // on the downbeat, so every act change (and every cat falling asleep) lands
    // exactly on a bar line no matter when the click or key that caused it came.
    fun void run()
    {
        while( true )
        {
            clock.barEvent => now;
            // catnip lasts about one 4-bar phrase
            if( night.catnip > 0 )
            {
                night.catnip--;
                if( night.catnip == 0 ) { mix.catnip( 0 ); setWobble( 0 ); }
            }
            if( night.state == Night.NIGHT )
            {
                awakeBand() => int band;
                if( band >= 6 )
                {
                    // the moon fills with the band, faster while the laser is on.
                    // laser = share of the last bar it was held, 0..1 (laserBar is seconds)
                    Math.min( 1, night.laserBar / (clock.barDur() / second) ) => float laser;
                    // per bar: 6 cats alone add 0.036 (about 28 bars to full);
                    // holding the laser the whole bar adds 0.05 more (about 12 bars)
                    night.charge + 0.006 * band + 0.05 * laser => night.charge;
                }
                // reset every bar, even below six cats, so laser time can't bank up
                0 => night.laserBar;
                if( night.charge >= 1 )
                {
                    1 => night.charge;
                    Night.BREAK => night.state; now => night.actStart;
                    world.say( "..." );
                }
            }
            // the break lasts exactly one bar: the next downbeat is the drop
            else if( night.state == Night.BREAK )
            {
                Night.DROP => night.state; now => night.actStart; 0 => night.dropBar;
                setLush( 1 );
                1.0 => world.flash;       // the pink sky flash, decays in the frame loop
                mix.pounce();
                unlock( 8 );
            }
            else if( night.state == Night.DROP )
            {
                night.dropBar++;
                if( night.dropBar >= 16 ) startDawn();
            }
            else if( night.state == Night.DAWN )
            {
                night.dawnBar++;
                // two bars of dawn with everyone, then one cat falls asleep each bar,
                // the drums last, the old cat after them, and morning one bar later
                night.dawnBar - 2 => int k;
                if( k >= 0 && k < 7 ) spork ~ fallAsleep( seq.tracks[sleepOrder[k]] );
                if( k == 7 ) spork ~ fallAsleep( seq.tracks[seq.OLD] );
                if( k == 8 )
                {
                    Night.MORNING => night.state; world.say( "9/9  good morning." );
                    spork ~ mix.ramp( mix.purrBus, 0.0, clock.barDur() * 4 );
                    world.setHint( "n  for another night." );
                }
            }
        }
    }
}
