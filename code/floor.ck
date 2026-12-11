//-----------------------------------------------------------------------------
// name: floor.ck
// desc: Floor + StepCell: the rooftop floor in front of the cats: one row of
//       16 paw prints per cat (the grid). a paw's *height* in its lane is its
//       value: louder for drums, higher pitch for melodic cats, a different
//       voicing for the chord cat. "higher paw = more" is the one rule.
//       a paw flashes (in its cat's eye color) at the moment it sounds.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "util.ck"
@import "sequencer.ck"

// one paw print: a pad and three toes sharing one material, so a single
// color() call per frame lights the whole paw. all its animation state lives
// here; Floor.update does the easing.
public class StepCell extends GGen
{
    FlatMaterial m;
    GMesh pad;
    GMesh toe[3];
    0.0 => float flash;       // 1 on hit, decays with the note
    0 => int seen;            // last Track.cellHits value this paw reacted to
    0.0 => float hover;       // 0..1, eases toward 1 while the mouse is over it
    0.0 => float shown;       // animated value position (springs to target)
    0.0 => float pop;         // little scale pop on toggle

    // make the meshes. a separate call from Floor.setup, since StepCells are
    // created as array elements and can't take constructor args.
    fun void build()
    {
        // pad squashed a little wider than tall; toes in a shallow arc above it
        Mk.circle( this, 0.125, m ) @=> pad; pad.sca( @(1.15, 0.95, 1) );
        [ @(-0.125, 0.135), @(0.0, 0.18), @(0.125, 0.135) ] @=> vec2 tp[];
        for( 0 => int i; i < 3; i++ ) { Mk.circle( this, 0.052, m ) @=> toe[i]; toe[i].pos( @(tp[i].x, tp[i].y, 0) ); }
    }
}

// the grid: 8 lanes x 16 paws, plus the playhead beam and two eye icons per
// lane. it never touches audio. each frame it reads the tracks and the clock
// and eases its paws toward what it reads.
public class Floor extends GGen
{
    Sequencer @ seq;
    Night @ night;
    Clock @ clock;
    vec3 eyeCols[8];
    StepCell cells[8][16];
    FlatMaterial mBeam; GMesh beam; GMesh beamZoom;
    FlatMaterial mFloor; GMesh slab;
    FlatMaterial mTick; GMesh ticks[4];
    FlatMaterial mIcon[8]; GMesh icon[8][2];
    float rowVis[8];          // 0..1 per lane: fades in when its cat wakes, out when it sleeps

    // layout (recomputed on resize). world units: the view is 10 tall, so the
    // floor sits in the lower half under the ledge, y = -1.62 down to about -4.6
    0.0 => float L; 0.0 => float R; 0.0 => float cw;   // grid left/right edge, cell width
    -1.62 => float top;       // centre of lane 0 (lanes go down from here)
    0.425 => float rh;        // lane height
    -1 => int hoverT; -1 => int hoverS;   // cell under the mouse, set by main.ck from pick()

    // build the floor slab, beams, beat ticks, paws and eye icons. cols are the
    // cats' eye colors (linear), so a lane flashes in its own cat's color.
    // positions come later from layout(), which needs the window aspect.
    fun void setup( Sequencer s, Night n, Clock c, vec3 cols[] )
    {
        s @=> seq; n @=> night; c @=> clock;
        for( 0 => int i; i < 8; i++ ) cols[i] => eyeCols[i];
        mFloor.color( Col.hex( 0x06070d ) );
        Mk.rect( this, 1, 1, mFloor ) @=> slab;
        mBeam.color( Col.hex( 0x0e1126 ) );
        // unit quads: layout and update size them with sca() every frame
        Mk.rect( this, 1, 1, mBeam ) @=> beam;
        Mk.rect( this, 1, 1, mBeam ) @=> beamZoom;
        mTick.color( Col.hex( 0x1a1d33 ) );
        for( 0 => int i; i < 4; i++ ) Mk.rect( this, 1, 1, mTick ) @=> ticks[i];
        for( 0 => int t; t < 8; t++ )
        {
            for( 0 => int i; i < 16; i++ ) { cells[t][i] --> this; cells[t][i].build(); }
            for( 0 => int e; e < 2; e++ ) Mk.circle( this, 0.04, mIcon[t] ) @=> icon[t][e];
        }
    }

    // fit the grid to the window width. halfW is half the visible width in world
    // units (5 x aspect). called on startup and on every resize.
    fun void layout( float halfW )
    {
        // the left margin leaves room for each lane's pair of eye icons
        -halfW + 1.05 => L; halfW - 0.45 => R;
        (R - L) / 16.0 => cw;
        // dark slab from just above lane 0 down to y = -5.2, past the bottom edge (-5)
        slab.pos( @(0, (top + rh * 0.6 + -5.2) / 2, -0.2) ).sca( @(halfW * 2 + 1, (top + rh * 0.6) - -5.2, 1) );
        for( 0 => int t; t < 8; t++ )
        {
            rowY( t ) => float y;
            for( 0 => int i; i < 16; i++ ) cells[t][i].pos( @(colX( i ), y, 0) );
            icon[t][0].pos( @(L - 0.42, y + 0.03, 0) ); icon[t][1].pos( @(L - 0.26, y + 0.03, 0) );
        }
        // a small tick under each beat (every 4th step), below the last lane
        for( 0 => int i; i < 4; i++ ) ticks[i].pos( @(colX( i * 4 ), rowY( 7 ) - rh * 0.55, 0) ).sca( @(0.05, 0.05, 1) );
    }

    // centre x of step i. each group of four steps is nudged 0.06 right so the
    // beats read as groups; the -0.09 recentres the grid (three gaps of 0.06, halved).
    fun float colX( int i ) { return L + cw * (i + 0.5) + 0.06 * (i / 4) - 0.09; }
    // centre y of lane t
    fun float rowY( int t ) { return top - rh * t; }

    // which cell is under p (world coords, from the mouse)? returns t*16+s or -1.
    // packed into one int so main.ck gets track and step back in one call.
    fun int pick( vec2 p )
    {
        if( p.x < L || p.x > R ) return -1;
        // lane t spans rowY(t) +- rh/2, so measure down from the top lane's top edge
        ((top + rh * 0.5 - p.y) / rh) $ int => int t;
        // $ int truncates toward zero, so a point a little above the grid would
        // also give t = 0. the explicit y test rejects it.
        if( p.y > top + rh * 0.5 || t < 0 || t > 7 ) return -1;
        // lanes of sleeping cats are hidden, so they shouldn't take clicks
        // even columns, ignoring colX's beat gaps: those shift a paw by at most
        // 0.09, small next to a cell width of 0.7 or more
        if( rowVis[t] < 0.5 ) return -1;
        ((p.x - L) / cw) $ int => int s;
        if( s < 0 || s > 15 ) return -1;
        return t * 16 + s;
    }

    // per-frame animation. dt is frame time in seconds. everything eases with
    // Ease.toward (exponential, frame-rate independent), so it looks the same
    // at 30 or 120 fps.
    fun void update( float dt )
    {
        // cap dt so a stalled frame (window drag, screenshot) doesn't make things jump
        Math.min( dt, 1.0 / 20 ) => dt;
        // playhead beam: a soft column of light that slides with the clock
        // phase is interpolated from audio time since the last tick, so the beam
        // glides between ticks instead of stepping at the frame rate
        clock.phase() * 16 => float ph;
        // the beam only lights lanes that have a cat awake
        0 => int lastVis; for( 0 => int r; r < 8; r++ ) if( rowVis[r] > 0.3 ) r => lastVis;
        rowY( 0 ) + rh * 0.5 => float y0; rowY( lastVis ) - rh * 0.5 => float y1;
        // break and morning: the floor goes dark and the beam collapses to zero height
        night.state == Night.BREAK || night.state == Night.MORNING => int dark;
        // colX's formula with a fractional step (and no + 0.5), so the beam
        // slides across each cell during its step
        beam.pos( @(L + cw * ph - 0.09 + 0.06 * ((ph $ int) / 4), (y0 + y1) / 2, -0.1) ).sca( @(cw * 0.9, (y0 - y1) * (1 - dark), 1) );
        // zoomies: drums have their own, faster playhead
        if( night.zoomies )
        {
            // twice the speed, wrapping every half bar, over lanes 0..2 (the drums)
            (clock.phase() * 32) % 16.0 => float pz;
            beamZoom.pos( @(L + cw * pz - 0.09 + 0.06 * ((pz $ int) / 4), (rowY( 0 ) + rowY( 2 )) / 2, -0.09) ).sca( @(cw * 0.6, rh * 3, 1) );
            // the normal beam shrinks to the five melodic lanes below
            beam.pos( @(beam.posX(), (rowY( 3 ) + rh * 0.5 + y1) / 2, -0.1) ).sca( @(cw * 0.9, rh * 5 * (1 - dark), 1) );
        }
        else beamZoom.sca( @(0, 0, 1) );

        for( 0 => int t; t < 8; t++ )
        {
            seq.tracks[t] @=> Track tr;
            tr.awake && !tr.asleep => int on;
            Ease.toward( rowVis[t], on, 3, dt ) => rowVis[t];
            rowVis[t] * (1 - dark) => float rv;
            mIcon[t].color( eyeCols[t] * 0.6 * rv );
            for( 0 => int i; i < 16; i++ )
            {
                cells[t][i] @=> StepCell c;
                tr.row[i] => int v;
                // the sequencer bumps cellHits on audio time; a changed count means
                // this paw sounded since the last frame, so flash it
                if( tr.cellHits[i] != c.seen ) { tr.cellHits[i] => c.seen; 1.0 => c.flash; }
                Ease.toward( c.flash, 0, 7, dt ) => c.flash;
                (t == hoverT && i == hoverS) => int h;
                Ease.toward( c.hover, h, 18, dt ) => c.hover;
                // value -> height inside the lane
                0.0 => float target;
                // value 1 sits at the bottom, maxVal at the top; max(1, ..) guards
                // against dividing by zero for a cat with a single value
                if( v > 0 ) (v - 1.0) / Math.max( 1, tr.maxVal - 1 ) => target;
                Ease.toward( c.shown, target, 14, dt ) => c.shown;
                Ease.toward( c.pop, 0, 10, dt ) => c.pop;
                vec3 col;
                // lit paws idle at 0.32 of the eye color; a hit pushes them to about
                // 3.5x, past the bloom threshold of 1, so only the sounding paw glows
                if( v > 0 ) eyeCols[t] * (0.32 + 3.2 * c.flash) => col;
                else Col.hex( 0x1b1e33 ) => col;
                // hover: a faint cool lift (colors are linear, so small numbers go a long way)
                col + @(0.02, 0.02, 0.03) * c.hover => col;
                c.m.color( col * rv );
                // rests sit at the lane floor; lit paws rise up to 0.17 with their value
                c.posY( rowY( t ) - 0.1 + 0.17 * c.shown * (v > 0) );
                // size: rest 0.5, lit 0.88, grown by hover and the toggle pop,
                // shrunk to 0.2 as the lane hides
                (0.5 + 0.38 * (v > 0)) * (1 + 0.25 * c.hover + 0.5 * c.pop) * (0.2 + 0.8 * rowVis[t]) => float sc;
                c.sca( sc );
            }
        }
    }
}
