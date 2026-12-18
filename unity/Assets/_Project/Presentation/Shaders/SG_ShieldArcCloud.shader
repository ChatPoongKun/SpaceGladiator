Shader "SpaceGladiator/ShieldArcCloud"
{
    Properties
    {
        [PerRendererData] _MainTex ("Sprite Texture", 2D) = "white" {}
        _Color ("Arc Color", Color) = (0.35, 0.85, 1.0, 1.0)
        _TimeSec ("Time Seconds", Float) = 0
        _Center ("Arc Center U", Float) = 0.5
        _HalfWidth ("Arc Half Width", Float) = 0.35
        _LitStart ("Lit Start U", Float) = 0.0
        _LitEnd ("Lit End U", Float) = 1.0
        _EndFeather ("End Feather", Float) = 0.08
        _ArcLenPx ("Arc Length Px", Float) = 180.0
        _RadSpanPx ("Radial Span Px", Float) = 24.0
        _BarV ("Bar V Center", Float) = 0.5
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
            "Queue" = "Transparent+10"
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
        Blend SrcAlpha One, Zero One
        ColorMask [_ColorMask]

        Pass
        {
            Name "ShieldArcCloud"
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

            float _SG_SimTime;

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                float _TimeSec;
                float _Center;
                float _HalfWidth;
                float _LitStart;
                float _LitEnd;
                float _EndFeather;
                float _ArcLenPx;
                float _RadSpanPx;
                float _BarV;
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

            float Fbm(float2 p)
            {
                float sum = 0.0;
                float amp = 0.52;
                float2x2 rot = float2x2(0.80, -0.60, 0.60, 0.80);
                for (int i = 0; i < 4; i++)
                {
                    sum += amp * VNoise(p);
                    p = mul(rot, p) * 2.04 + float2(13.7, 29.3);
                    amp *= 0.5;
                }
                return sum;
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
                float t = _TimeSec > 0.0001 ? _TimeSec : (_SG_SimTime > 0.0001 ? _SG_SimTime : _Time.y);
                float2 tc = IN.uv;
                float du = (tc.x - _Center) / max(_HalfWidth, 0.001);
                float dv = tc.y < _BarV
                    ? (tc.y - _BarV) / max(_BarV, 0.001)
                    : (tc.y - _BarV) / max(1.0 - _BarV, 0.001);

                float2 cloudP = float2((tc.x - _Center) * _ArcLenPx * 0.055, (tc.y - _BarV) * _RadSpanPx * 0.145);
                float2 drift1 = float2(-t * 0.34, t * 0.18);
                float2 drift2 = float2(t * 0.21, -t * 0.27);

                float warpA = Fbm(cloudP * 0.85 + drift1) - 0.5;
                float warpB = Fbm(cloudP * 0.95 + float2(4.2, 7.1) + drift2) - 0.5;
                float2 warped = float2(du + warpA * 0.65, dv + warpB * 0.55);

                float r2 = dot(warped, warped);
                float envelope = exp(-r2 * 1.75);
                float billow = Fbm(cloudP * 1.35 + float2(warpA * 1.35, warpB * 1.10) + drift1 * 0.65);

                float wisp = smoothstep(0.16, 0.82, billow * 0.72 + envelope * 0.58) * envelope;
                float mist = envelope * (0.35 + 0.65 * billow);

                float radEdgeMask = smoothstep(0.0, 0.28, tc.y) * smoothstep(1.0, 0.65, tc.y);
                float litMask = smoothstep(_LitStart - _EndFeather * 0.45, _LitStart + _EndFeather, tc.x)
                              * smoothstep(_LitEnd + _EndFeather * 0.45, _LitEnd - _EndFeather, tc.x);
                float arcTailMask = smoothstep(1.65, 0.85, abs(du));

                float density = (wisp * 0.78 + mist * 0.34) * radEdgeMask * litMask * arcTailMask;
                half3 outerVapor = lerp(IN.color.rgb, half3(1.0, 1.0, 1.0), 0.14h);
                half3 innerPuff = lerp(IN.color.rgb, half3(1.0, 1.0, 1.0), 0.72h);
                half3 rgb = lerp(outerVapor, innerPuff, (half)saturate(wisp * 1.15));
                return half4(rgb, (half)(saturate(density) * IN.color.a));
            }
            ENDHLSL
        }
    }
}
