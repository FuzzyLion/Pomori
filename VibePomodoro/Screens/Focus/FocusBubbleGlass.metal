#include <metal_stdlib>
using namespace metal;

namespace glass {
float highlight(float distance, float width) {
    return exp(-distance * distance / (width * width));
}

// The chord distance stays continuous where the angle wraps around the left shoulder.
float reflection(float angle, float direction, float spread) {
    return highlight(2.0 * sin((angle - direction) * 0.5), spread);
}
} // namespace glass

// Dark glass, drawn over the liquid and the readout. Angles start at the right and
// increase clockwise. Distances are in points, except for depth relative to the radius.
[[ stitchable ]] half4 bubbleGlass(
    float2 position, half4 source, float2 center,
    device const float *radii, int count,
    half4 tint, float fill, float height, float wallFraction, float2 touch
) {
    using namespace glass;
    float2 xy = position - center;
    float a = atan2(xy.y, xy.x);
    float t = (a / M_PI_F + 1.0) * 0.5 * float(count - 1);
    int i = clamp(int(t), 0, count - 2);
    float radius = mix(radii[i], radii[i + 1], t - float(i));
    float outer = radius - length(xy);
    if (outer < -0.75) return half4(0);
    float inner = outer - wallFraction * radius;
    float depth = max(0.0, outer) / radius;

    // The light from the upper left catches the two edges of the wall separately.
    // Transform the surface normal by the inverse transpose of the wall shear.
    // The light stays in the room as the glass leans underneath it.
    if (touch.x != 0.0) a = atan2(xy.y + touch.x * xy.x, xy.x);
    float key = reflection(a, -2.23, 0.59);
    float crown = reflection(a, -1.62, 0.50);
    float side = reflection(a, -0.36, 0.42);
    float opposite = reflection(a, 0.82, 0.48);
    float foot = reflection(a, 1.36, 0.37);
    float far = reflection(a, 2.77, 0.50);
    float facing = 0.09 + 0.76 * key + 0.33 * crown + 0.35 * side + 0.47 * opposite + 0.24 * far;
    float shade = (0.12 + 0.25 * opposite + 0.10 * key) * highlight(inner - 1.6, 3.8)
        + 0.36 * highlight(inner + 2.6, 1.85);
    float rim = highlight(outer - 0.15, 0.61) * (0.10 + 0.83 * facing)
        + highlight(outer - 1.05, 1.8) * facing * 0.26
        + highlight(inner - 0.05, 0.60) * (0.05 + 0.27 * key + 0.5 * side + 0.13 * far + 0.13 * crown);
    float wall = (1.0 - smoothstep(-0.2, 0.5, inner))
        * (0.01 + key * 0.19 + crown * 0.07 + far * 0.04 + side * 0.15);

    // A curved window reflection across the shoulder, and a softer return on the right.
    float sky = (key * 0.16 + crown * 0.08 + side * 0.07 + 0.016) * exp(-depth * 8.0);
    float u = a + 2.45;
    float offset = depth - 0.13 - 0.075 * u - 0.21 * u * u;
    float window = 0.10 * reflection(a, -2.19, 0.43) * highlight(depth - 0.19, 0.166)
        + 0.38 * reflection(a, -2.37, 0.34) * highlight(offset, 0.034)
        + 0.14 * reflection(a, -2.49, 0.26) * highlight(offset - 0.084, 0.067);
    float bounce = reflection(a, -0.53, 0.57)
        * (0.16 * highlight(depth - 0.10, 0.033) + 0.05 * highlight(depth - 0.19, 0.07));
    float cool = rim + wall + sky + window + bounce;

    // The lower wall picks up the phase color mainly below the liquid surface.
    float colored = (opposite + 0.45 * foot)
        * (highlight(inner + 0.7, 1.23) * 0.36 + highlight(inner + 1.2, 3.2) * 0.19)
        + opposite * highlight(inner - 3.1, 2.7) * 0.15 + foot * highlight(outer - 0.5, 0.73) * 0.22;
    colored = colored * 1.55 + 0.19 * reflection(a, 0.99, 0.55) * highlight(inner - 7.5, 10.5)
        + 0.09 * far * highlight(inner + 1.4, 1.9);
    float submerged = xy.y - touch.y * xy.x + (fill - 0.5) * height;
    colored *= (0.12 + 0.88 * smoothstep(-16.0, 12.0, submerged)) * smoothstep(0.0, 0.19, fill);

    float alpha = min(0.97, cool + colored);
    float3 reflected = cool * float3(0.90, 0.947, 1.0) + colored * mix(float3(tint.rgb), float3(1), 0.23);
    float3 rgb = reflected * alpha / max(0.0001, cool + colored);
    float coverage = 1.0 - smoothstep(-0.35, 0.75, -outer);
    return half4(float4(rgb, alpha + shade * (1.0 - alpha)) * coverage);
}
