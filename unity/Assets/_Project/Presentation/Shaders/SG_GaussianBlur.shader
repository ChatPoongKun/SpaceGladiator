Shader "SpaceGladiator/GaussianBlur"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "black" {}
        _BlurDir ("Blur Step Direction (XY)", Vector) = (0.0042, 0, 0, 0)
    }

    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" }
        Cull Off
        ZWrite Off
        ZTest Always

        Pass
        {
            Name "SeparableGaussianBlur9Tap"

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _BlurDir;
            CBUFFER_END

            Varyings vert(Attributes input)
            {
                return Vert(input);
            }

            half4 frag(Varyings input) : SV_Target
            {
                float2 tc = input.texcoord;
                float2 step = _BlurDir.xy;
                half4 sum = SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, tc) * 0.227027h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc + step * 1.0, 0.001, 0.999)) * 0.1945946h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc - step * 1.0, 0.001, 0.999)) * 0.1945946h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc + step * 2.0, 0.001, 0.999)) * 0.1216216h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc - step * 2.0, 0.001, 0.999)) * 0.1216216h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc + step * 3.0, 0.001, 0.999)) * 0.054054h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc - step * 3.0, 0.001, 0.999)) * 0.054054h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc + step * 4.0, 0.001, 0.999)) * 0.016216h;
                sum += SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, clamp(tc - step * 4.0, 0.001, 0.999)) * 0.016216h;
                return sum;
            }
            ENDHLSL
        }
    }
}
