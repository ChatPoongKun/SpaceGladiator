Shader "SpaceGladiator/HullSteel"
{
    Properties
    {
        [PerRendererData] _MainTex ("Sprite Texture", 2D) = "white" {}
        _Color ("Base Color", Color) = (0.95, 0.54, 0.43, 1.0)
        _HalfT ("Half Thickness", Float) = 3.5
        _Heat ("Critical Heat", Float) = 0.0
        _StencilComp ("Stencil Comparison", Float) = 8
        _Stencil ("Stencil ID", Float) = 0
        _StencilOp ("Stencil Operation", Float) = 0
        _StencilWriteMask ("Stencil Write Mask", Float) = 255
        _StencilReadMask ("Stencil Read Mask", Float) = 255
        _ColorMask ("Color Mask", Float) = 15
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Transparent+5"
            "IgnoreProjector" = "True"
            "CanUseSpriteAtlas" = "True"
        }

        Stencil
        {
            Ref [_Stencil]
            Comp [_StencilComp]
            Pass [_StencilOp]
            ReadMask [_StencilReadMask]
            WriteMask [_StencilWriteMask]
        }

        Cull Off
        Lighting Off
        ZWrite Off
        ZTest [unity_GUIZTestMode]
        Blend SrcAlpha OneMinusSrcAlpha, Zero One
        ColorMask [_ColorMask]

        Pass
        {
            Name "HullSteel"
            Tags { "LightMode" = "Universal2D" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float2 uv : TEXCOORD0;
                half4 color : COLOR;
            };

            struct Varyings
            {
                float4 positionHCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                half4 color : COLOR;
            };

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                float _HalfT;
                float _Heat;
            CBUFFER_END

            float Hash21(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float VNoise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                float a = Hash21(i);
                float b = Hash21(i + float2(1.0, 0.0));
                float c = Hash21(i + float2(0.0, 1.0));
                float d = Hash21(i + float2(1.0, 1.0));
                return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
            }

            float LugHeight(float2 pPx)
            {
                float cellSize = 3.55;
                float2 gp = pPx / cellSize;
                float2 cid = floor(gp);
                float2 loc = frac(gp) - 0.5;
                float parity = fmod(abs(cid.x + cid.y), 2.0);
                float cs = 0.70710678;
                float sn = parity < 0.5 ? 0.70710678 : -0.70710678;
                float2 r = float2(loc.x * cs - loc.y * sn, loc.x * sn + loc.y * cs);
                float ax = abs(r.x) / 0.45;
                if (ax >= 1.0) return 0.0;
                float halfW = 0.185 * (1.0 - ax * ax);
                float ay = abs(r.y) / max(halfW, 0.001);
                if (ay >= 1.0) return 0.0;
                return smoothstep(0.0, 0.75, clamp(1.0 - ay * ay, 0.0, 1.0)) * (1.0 - 0.35 * ax * ax);
            }

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionHCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = IN.uv;
                OUT.color = IN.color * _Color;
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                float2 p = IN.uv;
                float patina = 0.65 * VNoise(p * 0.16) + 0.35 * VNoise(p * 0.38 + float2(3.1, 7.4));
                float brush = VNoise(float2(p.x * 0.26, p.y * 1.45)) - 0.5;

                float2 lightDir = float2(-0.70710678, 0.70710678);
                float hC = LugHeight(p);
                float hL = LugHeight(p + lightDir * 0.33);
                float hR = LugHeight(p - lightDir * 0.33);
                float hShadow = LugHeight(p + lightDir * 0.62);

                float slope = hR - hL;
                float litFace = clamp(slope * 1.45, 0.0, 1.0);
                float darkFace = clamp(-slope * 1.35, 0.0, 1.0);
                float castShadow = clamp((hShadow - hC) * 1.15, 0.0, 1.0);

                float3 rawSteel = float3(0.45, 0.47, 0.50) * (0.72 + 0.46 * patina) + float3(brush * 0.07, brush * 0.07, brush * 0.07);
                float3 rgb = lerp(rawSteel, IN.color.rgb * (0.55 + 0.35 * patina), 0.18);

                rgb *= (1.0 - 0.72 * castShadow);
                rgb = lerp(rgb, float3(0.72, 0.75, 0.79), hC * 0.48);
                rgb *= (1.0 - 0.52 * darkFace);
                rgb += float3(0.95, 0.97, 1.0) * (litFace * 0.58 + hC * hC * 0.16);

                float vNorm = clamp(p.y / max(_HalfT, 0.001), -1.0, 1.0);
                if (vNorm > 0.66)
                {
                    float lift = 0.14 * ((vNorm - 0.66) / 0.34);
                    rgb += float3(lift, lift, lift);
                }
                else if (vNorm < -0.58)
                {
                    rgb *= 1.0 - 0.34 * ((-0.58 - vNorm) / 0.42);
                }

                rgb = lerp(rgb, lerp(IN.color.rgb, float3(1.0, 1.0, 1.0), 0.32), clamp(_Heat, 0.0, 1.0) * 0.65);
                return half4(saturate(rgb), IN.color.a);
            }
            ENDHLSL
        }
    }
}
