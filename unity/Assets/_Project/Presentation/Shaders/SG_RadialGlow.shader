Shader "SpaceGladiator/RadialGlow"
{
    Properties
    {
        _Color ("Glow Color", Color) = (0.36, 0.86, 1.0, 1.0)
        _Falloff ("Gaussian Falloff", Float) = 3.2
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Transparent"
        }

        Pass
        {
            Name "RadialGlow"
            Tags { "LightMode" = "Universal2D" }
            Blend SrcAlpha One, Zero One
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

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                float _Falloff;
            CBUFFER_END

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
                float2 d = IN.uv * 2.0 - 1.0;
                float r2 = dot(d, d);
                float mask = saturate(1.0 - r2);
                float glow = exp(-r2 * _Falloff) * mask;
                return half4(IN.color.rgb, (half)(IN.color.a * glow));
            }
            ENDHLSL
        }
    }
}
