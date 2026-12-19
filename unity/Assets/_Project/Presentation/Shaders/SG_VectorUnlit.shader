Shader "SpaceGladiator/VectorUnlit"
{
    Properties
    {
        _Color ("Tint", Color) = (1, 1, 1, 1)
        _HdrScale ("HDR Scale", Float) = 1.0
        _SrcBlend ("Src Blend", Float) = 5
        _DstBlend ("Dst Blend", Float) = 10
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
            Name "Universal2DVector"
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
                half4 color : COLOR;
            };

            struct Varyings
            {
                float4 positionHCS : SV_POSITION;
                half4 color : COLOR;
            };

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                half _HdrScale;
            CBUFFER_END

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionHCS = TransformObjectToHClip(IN.positionOS.xyz);
                half4 col = IN.color;
                #ifndef UNITY_COLORSPACE_GAMMA
                    // Mesh.SetColors(Color32) delivers raw sRGB bytes without automatic decoding; convert RGB to linear so the sRGB framebuffer matches LÖVE2D exactly.
                    col.rgb = pow(max(col.rgb, 0.0h), 2.2h);
                #endif
                OUT.color.rgb = col.rgb * _Color.rgb * _HdrScale;
                OUT.color.a = col.a * _Color.a;
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                return IN.color;
            }
            ENDHLSL
        }
    }
}
