using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

namespace SpaceGladiator.Presentation.Rendering
{
    /// <summary>
    /// URP 17 Render Graph feature capturing the scene color into a 320x180 2-pass
    /// separable Gaussian blur texture (_SG_FrostedBgTex) when IsActive is true.
    /// Zero GPU cost during normal combat when Armory/TechTree panels are closed.
    /// </summary>
    public sealed class SG_FrostedGlassBackdropFeature : ScriptableRendererFeature
    {
        public static bool IsActive { get; set; }

        [SerializeField] private Shader blurShader;
        private BackdropBlurPass _pass;

        public override void Create()
        {
            if (blurShader == null)
            {
                blurShader = Shader.Find("SpaceGladiator/GaussianBlur");
            }
            _pass = new BackdropBlurPass(blurShader)
            {
                renderPassEvent = RenderPassEvent.AfterRenderingPostProcessing
            };
        }

        public override void AddRenderPasses(ScriptableRenderer renderer, ref RenderingData renderingData)
        {
            if (!IsActive || _pass == null) return;
            if (renderingData.cameraData.renderType != CameraRenderType.Base) return;
            if (renderingData.cameraData.cameraType == CameraType.Preview) return;
            renderer.EnqueuePass(_pass);
        }

        protected override void Dispose(bool disposing)
        {
            _pass?.Dispose();
            _pass = null;
        }

        private sealed class BackdropBlurPass : ScriptableRenderPass
        {
            private const int BlurWidth = 320;
            private const int BlurHeight = 180;
            private static readonly int BlurDirProp = Shader.PropertyToID("_BlurDir");
            private static readonly int GlobalFrostedTexProp = Shader.PropertyToID("_SG_FrostedBgTex");

            private Material _blurMatH;
            private Material _blurMatV;

            public BackdropBlurPass(Shader shader)
            {
                if (shader != null)
                {
                    _blurMatH = new Material(shader);
                    _blurMatH.SetVector(BlurDirProp, new Vector4(1.35f / BlurWidth, 0f, 0f, 0f));

                    _blurMatV = new Material(shader);
                    _blurMatV.SetVector(BlurDirProp, new Vector4(0f, 1.35f / BlurHeight, 0f, 0f));
                }
            }

            public override void RecordRenderGraph(RenderGraph renderGraph, ContextContainer frameData)
            {
                if (_blurMatH == null || _blurMatV == null) return;
                UniversalResourceData resourceData = frameData.Get<UniversalResourceData>();
                TextureHandle source = resourceData.activeColorTexture;
                if (!source.IsValid()) return;

                var desc = new TextureDesc(BlurWidth, BlurHeight)
                {
                    name = "_SG_FrostedBlurTemp",
                    colorFormat = UnityEngine.Experimental.Rendering.GraphicsFormat.R8G8B8A8_UNorm,
                    filterMode = FilterMode.Bilinear,
                    wrapMode = TextureWrapMode.Clamp,
                    clearBuffer = false
                };

                TextureHandle blurTemp = renderGraph.CreateTexture(desc);
                desc.name = "_SG_FrostedBgTex";
                TextureHandle blurResult = renderGraph.CreateTexture(desc);

                renderGraph.AddBlitPass(new RenderGraphUtils.BlitMaterialParameters(source, blurTemp, _blurMatH, 0), "SG_FrostedBlurH");
                renderGraph.AddBlitPass(new RenderGraphUtils.BlitMaterialParameters(blurTemp, blurResult, _blurMatV, 0), "SG_FrostedBlurV");

                using (var builder = renderGraph.AddRasterRenderPass<GlobalBindPassData>("SG_BindFrostedBgTex", out var passData))
                {
                    passData.Result = blurResult;
                    builder.UseTexture(blurResult, AccessFlags.Read);
                    builder.SetGlobalTextureAfterPass(blurResult, GlobalFrostedTexProp);
                    builder.AllowPassCulling(false);
                    builder.SetRenderFunc(static (GlobalBindPassData _, RasterGraphContext _) => { });
                }
            }

            public void Dispose()
            {
                if (_blurMatH != null) Object.DestroyImmediate(_blurMatH);
                _blurMatH = null;
                if (_blurMatV != null) Object.DestroyImmediate(_blurMatV);
                _blurMatV = null;
            }

            private class GlobalBindPassData
            {
                public TextureHandle Result;
            }
        }
    }
}
