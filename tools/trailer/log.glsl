//!HOOK MAIN
//!BIND HOOKED
//!DESC the HDR frame's linear light (up to 16 times SDR white) as a log curve: cut.py turns it back

vec4 hook() {
    vec4 c = HOOKED_texOff(0);
    c.rgb = log2(1.0 + 50.0 * clamp(c.rgb, 0.0, 16.0)) / log2(801.0);
    return c;
}
