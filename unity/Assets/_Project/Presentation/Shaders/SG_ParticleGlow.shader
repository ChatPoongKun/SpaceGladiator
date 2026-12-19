Shader "SpaceGladiator/ParticleGlow"
{
    Properties
    {
        _SrcBlend ("Src Blend", Float) = 5
        _DstBlend ("Dst Blend", Float) = 1
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Transparent+5"
        }

        Pass
        {
            Name "ParticleGlow"
            Tags { "LightMode" = "Universal2D" }
            Blend [_SrcBlend] [_DstBlend], Zero One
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

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionHCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = IN.uv;
                half4 col = IN.color;
                #ifndef UNITY_COLORSPACE_GAMMA
                    col.rgb = pow(max(col.rgb, 0.0h), 2.2h);
                #endif
                OUT.color = col;
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                // uv in [0,1]: centered at (0.5, 0.5)
                // Pack shape mode via sign of uv.x: normal radial glow has uv in [0,1],
                // spark streak uses uv.x in [2,3] (mapped back to [0,1]).
                if (IN.uv.x > 1.5)
                {
                    float su = IN.uv.x - 2.0;
                    float sv = (IN.uv.y - 0.5) * 2.0;
                    float along = smoothstep(0.0, 0.18, su) * smoothstep(1.0, 0.55, su);
                    float core = exp(-sv * sv * 9.0);
                    float halo = exp(-sv * sv * 2.6) * 0.45;
                    float intensity = along * (core + halo);
                    half3 rgb = IN.color.rgb * (1.0h + (half)(core * along * 0.65));
                    return half4(rgb, (half)(saturate(intensity) * IN.color.a));
                }

                float2 d = (IN.uv - 0.5) * 2.0;
                float r2 = dot(d, d);
                if (r2 >= 1.0) discard;
                float gauss = exp(-r2 * 4.2);
                float core = exp(-r2 * 14.0);
                float falloff = saturate((gauss * 0.72 + core * 0.65) * (1.0 - r2));
                half3 rgb = IN.color.rgb * (1.0h + (half)(core * 0.55));
                return half4(rgb, (half)(falloff * IN.color.a));
            }
            ENDHLSL
        }
    }
}
