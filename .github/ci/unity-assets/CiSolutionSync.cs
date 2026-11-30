using System;
using System.IO;
using System.Reflection;
using UnityEditor;
using UnityEngine;

namespace UpmCi
{
    // Generates the .sln/.csproj that SonarScanner for .NET builds and analyzes.
    // Uses com.unity.ide.visualstudio's SDK-style generator (buildable with plain
    // `dotnet build`); accessed via reflection because the types are internal.
    public static class SolutionSync
    {
        // Entry point for -executeMethod (manual usage).
        public static void Sync()
        {
            Generate();
            EditorApplication.Exit(0);
        }

        internal static void Generate()
        {
            var assembly = Assembly.Load("Unity.VisualStudio.Editor");
            var factoryType = assembly.GetType("Microsoft.Unity.VisualStudio.Editor.GeneratorFactory");
            var styleType = assembly.GetType("Microsoft.Unity.VisualStudio.Editor.GeneratorStyle");
            if (factoryType == null || styleType == null)
                throw new InvalidOperationException("GeneratorFactory/GeneratorStyle not found. Is com.unity.ide.visualstudio installed?");

            var sdkStyle = Enum.Parse(styleType, "SDK");
            var generator = factoryType
                .GetMethod("GetInstance", BindingFlags.Public | BindingFlags.Static)
                .Invoke(null, new[] { sdkStyle });
            generator.GetType().GetMethod("Sync").Invoke(generator, null);

            var projectDir = Directory.GetParent(Application.dataPath).FullName;
            Debug.Log($"[CiSolutionSync] Solution generated at {projectDir}");
        }
    }

    // Piggybacks on the test-runner Unity session (the test stage passes
    // -generateSolution) so no extra Unity launch / license activation is needed.
    [InitializeOnLoad]
    public static class SolutionSyncHook
    {
        static SolutionSyncHook()
        {
            if (Array.IndexOf(Environment.GetCommandLineArgs(), "-generateSolution") < 0)
                return;

            try
            {
                SolutionSync.Generate();
            }
            catch (Exception e)
            {
                Debug.LogError($"[CiSolutionSync] Solution generation failed: {e}");
            }
        }
    }
}
