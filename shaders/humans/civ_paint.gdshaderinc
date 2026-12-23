// Colours of people. Pictures hold only light and shade (0.5 is the usual colour); what is what comes from
// the vertex (colour zone), and each person has a row of zone colours in people_palette.
// Zones: 0 as painted, 1 top, 2 under, 3 legs, 4 shoes, 5 skin, 6 hair, 7 hat,
// 8 what is special about an outfit: scarf, vest, apron, tie.
#ifndef CIV_PAINT
#define CIV_PAINT

uniform sampler2D people_palette : source_color, filter_nearest, repeat_disable;

lowp vec3 zone_color(int zone, int person) {
	return texelFetch(people_palette, ivec2(zone, person), 0).rgb * 2.0;
}

#endif
