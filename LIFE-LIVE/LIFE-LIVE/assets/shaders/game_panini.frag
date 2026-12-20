#version 460 core

#include "include/s3d_backend.glsl"
#include "include/game_panini.glsl"

layout(location = 0) out vec4 FragColor;
layout(location = 0) in vec2 uv;

#if defined(S3D_VULKAN)
layout(set = 0, binding = 0, std140)
#else
layout(binding = 0, std140)
#endif
    uniform PaniniFrameBlock
{
	vec4 projection;
	vec4 tuning;
}
paniniFrame;
S3D_RESOURCE(0, 1) uniform sampler2D u_scene;

void main()
{
	vec2 sourceUv = PaniniSourceUv(uv, paniniFrame.projection, paniniFrame.tuning);
	FragColor = texture(u_scene, S3DFramebufferUv(sourceUv));
}
