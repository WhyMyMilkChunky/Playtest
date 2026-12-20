struct Corpse
{
	mat4 view;
	mat4 worlds[24];
	vec4 pieces[24];
	vec4 joints[15];
	mat4 seams[15];
	vec4 indirectRed, indirectGreen, indirectBlue;
};
S3D_RESOURCE(0, 1) layout(std430) readonly buffer GoreInstances { Corpse corpses[]; };
