vec2 WoundChartCorner(uint chart)
{
	uint corner = (chart >> 28u) & 3u;
	return vec2(corner == 1u ? 1.0 : 0.0, corner == 2u ? 1.0 : 0.0);
}
