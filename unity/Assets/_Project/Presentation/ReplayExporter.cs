using System;
using System.Diagnostics;
using System.IO;
using SpaceGladiator.Replay;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    public sealed class ReplayExportResult
    {
        public bool Success;
        public string OutputDirectory;
        public string VideoFilePath;
        public int ExportedFrames;
        public string Message;
    }

    /// <summary>
    /// Offscreen RenderTexture PNG sequence exporter for ReplayRecording,
    /// with optional ffmpeg H.264/MP4 encoding when ffmpeg is available on PATH.
    /// </summary>
    public static class ReplayExporter
    {
        public static ReplayExportResult ExportRecordingToPngSequence(
            ReplayRecording recording,
            SnapshotInterpolator interpolator,
            BattleSceneRenderer renderer,
            Camera renderCamera,
            string outputDirectory = null,
            int width = 1280,
            int height = 720,
            bool tryFfmpegMux = true)
        {
            if (recording == null || recording.Frames.Count == 0)
            {
                return new ReplayExportResult { Success = false, Message = "No replay frames to export." };
            }

            string dir = string.IsNullOrEmpty(outputDirectory)
                ? Path.Combine(Application.persistentDataPath, "Replays", DateTime.Now.ToString("yyyyMMdd_HHmmss"))
                : outputDirectory;
            Directory.CreateDirectory(dir);

            int frameCount = 0;
            if (renderCamera != null && renderer != null && interpolator != null)
            {
                var rt = new RenderTexture(width, height, 16, RenderTextureFormat.ARGB32);
                var tex = new Texture2D(width, height, TextureFormat.RGBA32, false);
                RenderTexture prevTarget = renderCamera.targetTexture;
                RenderTexture prevActive = RenderTexture.active;

                try
                {
                    renderCamera.targetTexture = rt;
                    float totalDur = MathF.Max(ReplayRecording.SampleDt, recording.Duration);
                    int totalSteps = Math.Max(1, (int)MathF.Ceiling(totalDur * ReplayRecording.SampleHz));

                    for (int i = 0; i < totalSteps; i++)
                    {
                        float t = recording.StartTime + i * ReplayRecording.SampleDt;
                        interpolator.EvaluateAt(t);
                        renderer.Render(interpolator, renderCamera);
                        renderCamera.Render();

                        RenderTexture.active = rt;
                        tex.ReadPixels(new Rect(0, 0, width, height), 0, 0);
                        tex.Apply();

                        byte[] png = tex.EncodeToPNG();
                        File.WriteAllBytes(Path.Combine(dir, $"frame_{i:00000}.png"), png);
                        frameCount++;
                    }
                }
                finally
                {
                    renderCamera.targetTexture = prevTarget;
                    RenderTexture.active = prevActive;
                    UnityEngine.Object.DestroyImmediate(rt);
                    UnityEngine.Object.DestroyImmediate(tex);
                }
            }

            string mp4Path = null;
            if (tryFfmpegMux && frameCount > 0)
            {
                string candidate = Path.Combine(dir, "highlight.mp4");
                if (TryRunFfmpeg(dir, candidate, ReplayRecording.SampleHz))
                {
                    mp4Path = candidate;
                }
            }

            return new ReplayExportResult
            {
                Success = frameCount > 0,
                OutputDirectory = dir,
                VideoFilePath = mp4Path,
                ExportedFrames = frameCount,
                Message = mp4Path != null
                    ? $"Exported {frameCount} PNG frames + MP4 ({mp4Path})"
                    : $"Exported {frameCount} PNG frames to {dir}"
            };
        }

        private static bool TryRunFfmpeg(string frameDir, string outputMp4, int fps)
        {
            try
            {
                var psi = new ProcessStartInfo
                {
                    FileName = "ffmpeg",
                    Arguments = $"-y -framerate {fps} -i \"{Path.Combine(frameDir, "frame_%05d.png")}\" -c:v libx264 -pix_fmt yuv420p \"{outputMp4}\"",
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardError = true,
                    RedirectStandardOutput = true
                };
                using Process proc = Process.Start(psi);
                if (proc == null) return false;
                proc.WaitForExit(15000);
                return proc.ExitCode == 0 && File.Exists(outputMp4);
            }
            catch
            {
                return false;
            }
        }
    }
}
