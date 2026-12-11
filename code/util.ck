//-----------------------------------------------------------------------------
// name: util.ck
// desc: small shared helpers for nine lives
//       - Col: colors written as sRGB hex (how a designer thinks) converted
//         to the linear values ChuGL renders with
//       - Mk:  one-liners for flat-shaded primitives (circle, rect, triangle)
//       - Ease: springs and lerps so nothing in the scene moves linearly
//
// author: Evelyn Song
// date: fall 2026, Music 256A / CS 476A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

// colors ---------------------------------------------------------------------
public class Col
{
    // sRGB hex (0xRRGGBB) -> linear rgb. ChuGL tonemaps + gamma-corrects the
    // output, so a "#0b0d1a" typed straight in would render much too bright.
    fun static vec3 hex( int h )
    {
        ((h >> 16) & 255) / 255.0 => float r;
        ((h >> 8) & 255) / 255.0 => float g;
        (h & 255) / 255.0 => float b;
        return @( Math.pow(r, 2.2), Math.pow(g, 2.2), Math.pow(b, 2.2) );
    }
    // linear interpolation between two colors
    fun static vec3 mix( vec3 a, vec3 b, float t )
    {
        Math.max( 0, Math.min( 1, t ) ) => t;
        return a + (b - a) * t;
    }
}

// mesh makers ------------------------------------------------------------------
// every visible thing is a flat (unlit) mesh; materials are passed in so the
// caller keeps a handle and can recolor per frame (that's how light = sound).
public class Mk
{
    fun static GMesh circle( GGen parent, float r, FlatMaterial m )
    {
        CircleGeometry g; g.build( r, 40, 0, 2 * pi );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static GMesh rect( GGen parent, float w, float h, FlatMaterial m )
    {
        PlaneGeometry g; g.build( w, h, 1, 1 );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static GMesh poly( GGen parent, vec2 pts[], FlatMaterial m )
    {
        PolygonGeometry g; g.build( pts );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static FlatMaterial mat( vec3 c )
    {
        FlatMaterial m; m.color( c );
        return m;
    }
}

// motion helpers ---------------------------------------------------------------
public class Ease
{
    // frame-rate independent exponential approach: x -> target
    fun static float toward( float x, float target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    fun static float clamp( float x, float lo, float hi )
    {
        return Math.max( lo, Math.min( hi, x ) );
    }
}

// a damped spring: gives anticipation + overshoot for free.
// kick it with .v (velocity); it rings back to 0.
public class Spring
{
    0.0 => float x;
    0.0 => float v;
    180.0 => float k;   // stiffness
    11.0 => float c;    // damping
    fun float step( float dt )
    {
        Math.min( dt, 1.0 / 30 ) => dt;      // don't explode on a frame hitch
        v + (-k * x - c * v) * dt => v;
        x + v * dt => x;
        return x;
    }
}
