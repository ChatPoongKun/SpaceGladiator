Shader "SpaceGladiator/FrostedGlass"
{
    Properties
    {
        [PerRendererData] _MainTex ("Fallback Backdrop", 2D) = "black" {}
        _Color ("Tint", Color) = (1, 1, 1, 1)
        _UseGlobalBg ("Use _SG_FrostedBgTex", Float) = 1.0
        _PaneSize ("Pane Size (px)", Vector) = (480, 640, 0, 0)
        _CursorUV ("Cursor UV", Vector) = (0.5, 0.5, 0, 0)
        _Refract ("Refraction Offset", Vector) = (0.004, -0.003, 0, 0)
        _HoverMix ("Hover Mix", Range(0, 1)) = 0
        _ChamferPx ("Bottom-Right Chamfer (px)", Float) = 10.0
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
            "Queue" = "Transparent"
            "IgnoreProjector" = "True"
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
        Blend SrcAlpha OneMinusSrcAlpha, One OneMinusSrcAlpha
        ColorMask [_ColorMask]

        Pass
        {
            Name "FrostedGlass"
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
                float4 screenPos : TEXCOORD1;
                half4 color : COLOR;
            };

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);
            TEXTURE2D(_SG_FrostedBgTex);
            SAMPLER(sampler_SG_FrostedBgTex);

            CBUFFER_START(UnityPerMaterial)
                float4 _MainTex_ST;
                half4 _Color;
                float _UseGlobalBg;
                float4 _PaneSize;
                float4 _CursorUV;
                float4 _Refract;
                float _HoverMix;
                float _ChamferPx;
            CBUFFER_END

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionHCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = TRANSFORM_TEX(IN.uv, _MainTex);
                OUT.screenPos = ComputeScreenPos(OUT.positionHCS);
                OUT.color = IN.color * _Color;
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                float2 uv = IN.uv;
                float2 paneSize = max(_PaneSize.xy, float2(1.0, 1.0));
                float2 px = float2(uv.x, 1.0 - uv.y) * paneSize;

                float chamferDist = (paneSize.x - px.x) + (paneSize.y - px.y);
                float chamferMask = _ChamferPx > 0.0
                    ? smoothstep(_ChamferPx - 1.0, _ChamferPx + 0.4, chamferDist)
                    : 1.0;

                float2 screenUV = IN.screenPos.xy / max(IN.screenPos.w, 0.0001);
                #if UNITY_UV_STARTS_AT_TOP
                if (_ProjectionParams.x < 0.0)
                {
                    screenUV.y = 1.0 - screenUV.y;
                }
                #endif

                float2 refrOffset = _Refract.xy + (uv - 0.5) * 0.0035;
                float2 bgUV = clamp((_UseGlobalBg > 0.5 ? screenUV : uv) + refrOffset, float2(0.002, 0.002), float2(0.998, 0.998));

                half3 bg = _UseGlobalBg > 0.5
                    ? SAMPLE_TEXTURE2D(_SG_FrostedBgTex, sampler_SG_FrostedBgTex, bgUV).rgb
                    : SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, bgUV).rgb;

                half3 glassBg = bg * half3(0.74, 0.86, 1.00) + half3(0.018, 0.036, 0.064);

                half3 plateTop = half3(0.095, 0.205, 0.330);
                half3 plateBot = half3(0.028, 0.050, 0.088);
                float gradT = saturate((1.0 - uv.y) * 0.72 + uv.x * 0.28);
                half3 tint = lerp(plateTop, plateBot, (half)gradT);

                float tintMix = lerp(0.56, 0.50, _HoverMix);
                half3 col = lerp(glassBg, tint, (half)tintMix);

                float2 grainCell = floor(px * 0.85);
                float noise = frac(sin(dot(grainCell, float2(12.9898, 78.233))) * 43758.5453);
                col += (half)((noise - 0.5) * 0.024);

                float2 reflDir = normalize(float2(0.62, 0.78));
                float bandCoord = dot(float2(uv.x, 1.0 - uv.y) - _CursorUV.xy * 0.45, reflDir);
                float sheen = exp(-pow((bandCoord - 0.18) * 3.8, 2.0));
                float sheen2 = exp(-pow((bandCoord + 0.36) * 5.2, 2.0)) * 0.45;
                col += half3(0.74, 0.90, 1.00) * (half)((sheen + sheen2) * (0.055 + 0.045 * _HoverMix));

                float dx = min(px.x, paneSize.x - px.x);
                float dy = min(px.y, paneSize.y - px.y);
                float edgeDist = min(dx, dy);
                float rim = exp(-edgeDist * 0.14);
                float topRim = exp(-px.y * 0.10);
                col += half3(0.36, 0.74, 1.00) * (half)(rim * (0.075 + 0.075 * _HoverMix));
                col += half3(0.56, 0.90, 1.00) * (half)(topRim * (0.045 + 0.035 * _HoverMix));

                float alpha = lerp(0.92, 0.97, _HoverMix) * chamferMask * IN.color.a;
                return half4(col * IN.color.rgb, (half)alpha);
            }
            ENDHLSL
        }
    }
}
