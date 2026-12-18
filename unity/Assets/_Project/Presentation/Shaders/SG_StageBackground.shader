Shader "SpaceGladiator/StageBackground"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "black" {}
        _Color ("Tint", Color) = (1, 1, 1, 1)
        _TimeSec ("Time Seconds", Float) = 0
        _Aspect ("Aspect Ratio (X, Y)", Vector) = (1.777, 1.0, 0, 0)
        _Mask1 ("Body Mask 1 (u, v, radius)", Vector) = (0, 0, 0, 0)
        _Mask2 ("Body Mask 2 (u, v, radius)", Vector) = (0, 0, 0, 0)
        _Amp ("Wave Amplitude", Float) = 0.0022
        _Shimmer ("Luma Shimmer", Float) = 0.06
        _Swirl ("Black Hole Swirl", Float) = 0.0
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Background+10"
        }

        Pass
        {
            Name "StageBackground"
            Tags { "LightMode" = "Universal2D" }
            Blend SrcAlpha OneMinusSrcAlpha, Zero One
            Cull Off
            ZWrite Off
            ZTest LEqual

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

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);
            float _SG_SimTime;

            CBUFFER_START(UnityPerMaterial)
                float4 _MainTex_ST;
                half4 _Color;
                float _TimeSec;
                float4 _Aspect;
                float4 _Mask1;
                float4 _Mask2;
                float _Amp;
                float _Shimmer;
                float _Swirl;
            CBUFFER_END

            float BodyMask(float2 tc, float3 mask, float2 aspect)
            {
                if (mask.z <= 0.0) return 1.0;
                float d = length((tc - mask.xy) * aspect);
                return smoothstep(mask.z, mask.z + 0.11, d);
            }

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionHCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = TRANSFORM_TEX(IN.uv, _MainTex);
                OUT.color = IN.color * _Color;
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                float t = _TimeSec > 0.0001 ? _TimeSec : (_SG_SimTime > 0.0001 ? _SG_SimTime : _Time.y);
                float2 tc = IN.uv;
                float edgeMask = smoothstep(0.0, 0.05, tc.x) * smoothstep(1.0, 0.95, tc.x)
                               * smoothstep(0.0, 0.05, tc.y) * smoothstep(1.0, 0.95, tc.y);
                float2 aspect = max(_Aspect.xy, float2(0.001, 0.001));
                float nebulaMask = BodyMask(tc, _Mask1.xyz, aspect) * BodyMask(tc, _Mask2.xyz, aspect) * edgeMask;

                float wave1 = sin(tc.y * 11.0 + t * 0.42 + cos(tc.x * 7.0 - t * 0.25));
                float wave2 = cos(tc.x * 9.5 - t * 0.36 + sin(tc.y * 8.0 + t * 0.29));
                float2 offset = float2(wave1, wave2) * (_Amp * nebulaMask);

                if (_Swirl > 0.0 && _Mask1.z > 0.0)
                {
                    float2 rel = (tc - _Mask1.xy) * aspect;
                    float r = length(rel);
                    float ring = smoothstep(_Mask1.z, _Mask1.z + 0.06, r)
                               * (1.0 - smoothstep(_Mask1.z + 0.14, _Mask1.z + 0.28, r));
                    float2 tang = r > 0.0001 ? float2(-rel.y, rel.x) / r : float2(0.0, 0.0);
                    offset += tang * (_Swirl * ring * edgeMask * (0.65 + 0.35 * sin(t * 0.6 + r * 28.0)));
                }

                float2 uv = clamp(tc + offset, float2(0.0, 0.0), float2(1.0, 1.0));
                half4 pixel = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, uv);

                float luma = dot(pixel.rgb, float3(0.299, 0.587, 0.114));
                float shimmer = 0.5 + 0.5 * sin(t * 1.15 + tc.x * 13.0 + tc.y * 8.0);
                float boost = 1.0 + _Shimmer * smoothstep(0.38, 0.88, luma) * shimmer * nebulaMask;
                pixel.rgb = min(pixel.rgb * (half)boost, half3(1.0, 1.0, 1.0));
                pixel.rgb = pow(max(pixel.rgb, half3(0.0001h, 0.0001h, 0.0001h)), 1.08h);
                half outAlpha = saturate(IN.color.a);

                return half4(pixel.rgb * IN.color.rgb, outAlpha);
            }
            ENDHLSL
        }
    }
}
