// A streak from where the cursor was to where it is, thin at the old end and
// gone in a quarter of a second, so a jump is easy to follow. Typing, which
// moves it a cell or two, leaves none.

const float DURATION = 0.25;
const float STRENGTH = 0.7;
const vec3 COLOUR = vec3(0.165, 0.631, 0.596); // Solarized cyan, #2aa198

// Cursors come as their top left corner, y going up, and their size
vec2 middle(vec4 cursor) {
    return cursor.xy + vec2(cursor.z, -cursor.w) * 0.5;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    float age = (iTime - iTimeCursorChange) / DURATION;
    if (age < 0.0 || age >= 1.0) return;

    vec2 from = middle(iPreviousCursor);
    vec2 to = middle(iCurrentCursor);
    vec2 path = to - from;

    // The cursor can be a thin bar: go by its height, about two cells wide
    float cell = iCurrentCursor.w;
    if (length(path) < cell * 1.4) return;

    // Its tail catches up with the cursor
    float along = dot(fragCoord - from, path) / dot(path, path);
    float tail = 1.0 - pow(1.0 - age, 3.0);
    if (along < tail || along > 1.0) return;

    float progress = (along - tail) / (1.0 - tail);
    float aside = length(fragCoord - from - path * along);
    float width = cell * 0.4 * progress;
    float shape = 1.0 - smoothstep(width - 1.0, width + 1.0, aside);

    // The background may be see-through, so its opacity is blended as well
    float amount = shape * progress * (1.0 - age) * STRENGTH;
    fragColor = mix(fragColor, vec4(COLOUR, 1.0), amount);
}
