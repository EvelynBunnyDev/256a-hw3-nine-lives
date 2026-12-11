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
// usage: imported by main.ck, not run on its own
//-----------------------------------------------------------------------------

// colors ---------------------------------------------------------------------
// static color helpers, so palette entries can stay in the hex a designer
// picks from a mockup instead of hand-converted floats
public class Col
{
    // sRGB hex (0xRRGGBB) -> linear rgb. ChuGL tonemaps + gamma-corrects the
    // output, so a "#0b0d1a" typed straight in would render much too bright.
    // pow 2.2 is the usual approximation of the sRGB curve; close enough
    // that the rendered pixel matches the mockup by eye.
    fun static vec3 hex( int h )
    {
        // unpack the three 8-bit channels and normalize to 0..1
        ((h >> 16) & 255) / 255.0 => float r;
        ((h >> 8) & 255) / 255.0 => float g;
        (h & 255) / 255.0 => float b;
        return @( Math.pow(r, 2.2), Math.pow(g, 2.2), Math.pow(b, 2.2) );
    }
    // linear interpolation between two colors, t clamped to 0..1 so callers
    // can pass a raw envelope or progress value without overshooting.
    // the mix happens in linear space, which is how light actually adds.
    fun static vec3 mix( vec3 a, vec3 b, float t )
    {
        Math.max( 0, Math.min( 1, t ) ) => t;
        return a + (b - a) * t;
    }
}

// mesh makers ------------------------------------------------------------------
// every visible thing is a flat (unlit) mesh; materials are passed in so the
// caller keeps a handle and can recolor per frame (that's how light = sound).
// each maker builds the geometry, attaches the mesh under `parent` and returns
// it so the caller can position and scale it.
public class Mk
{
    // filled disc of radius r. 40 segments: smooth at window scale, still cheap
    // with many cats' eyes and pupils on screen
    fun static GMesh circle( GGen parent, float r, FlatMaterial m )
    {
        CircleGeometry g; g.build( r, 40, 0, 2 * pi );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // w x h rectangle centred on its origin; one segment each way since it's
    // flat-shaded and never deformed
    fun static GMesh rect( GGen parent, float w, float h, FlatMaterial m )
    {
        PlaneGeometry g; g.build( w, h, 1, 1 );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // arbitrary filled polygon from 2d points (any shape a circle or rect
    // can't make); PolygonGeometry triangulates it for us
    fun static GMesh poly( GGen parent, vec2 pts[], FlatMaterial m )
    {
        PolygonGeometry g; g.build( pts );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // a fresh unlit material in linear color c (pass it through Col.hex first)
    fun static FlatMaterial mat( vec3 c )
    {
        FlatMaterial m; m.color( c );
        return m;
    }
}

// motion helpers ---------------------------------------------------------------
public class Ease
{
    // frame-rate independent exponential approach: x -> target.
    // closes the gap by a factor exp(-rate * dt) per frame; because
    // exponentials compose, two 8 ms frames land exactly where one 16 ms
    // frame would. rate is in 1/seconds (1 / rate = time constant).
    fun static float toward( float x, float target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    // keep x within lo..hi
    fun static float clamp( float x, float lo, float hi )
    {
        return Math.max( lo, Math.min( hi, x ) );
    }
}

// a damped spring: gives anticipation + overshoot for free.
// kick it with .v (velocity); it rings back to 0.
// with k = 180, c = 11 it rings at about 2 Hz with damping ratio ~0.4:
// one clear overshoot and a small wobble, then it settles.
public class Spring
{
    0.0 => float x;
    0.0 => float v;
    180.0 => float k;   // stiffness
    11.0 => float c;    // damping
    // advance one frame and return the new displacement.
    // semi-implicit euler: velocity first, then position from the *new*
    // velocity, which stays stable where plain euler would gain energy
    fun float step( float dt )
    {
        Math.min( dt, 1.0 / 30 ) => dt;      // don't explode on a frame hitch
        v + (-k * x - c * v) * dt => v;
        x + v * dt => x;
        return x;
    }
}
