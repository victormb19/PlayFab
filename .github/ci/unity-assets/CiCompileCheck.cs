using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Compilation;
using UnityEngine;

namespace UpmCi
{
    // Clean-room compilation check for the smoke stage: the package under test
    // is installed from its packed tarball into an empty project, and this runs
    // via -executeMethod to assert it actually resolved and built.
    //
    // Reaching this method already means the editor compiled everything (Unity
    // refuses -executeMethod when there are compiler errors), so the checks
    // below are about the package being genuinely there rather than silently
    // skipped -- an unresolved dependency does not fail the editor by itself.
    public static class CompileCheck
    {
        public static void Run()
        {
            var packageName = Environment.GetEnvironmentVariable("UPM_CI_PACKAGE_NAME");
            if (string.IsNullOrEmpty(packageName))
            {
                Fail("UPM_CI_PACKAGE_NAME is not set; cannot tell which package to check.");
                return;
            }

            var packagePath = "Packages/" + packageName;

            if (AssetDatabase.LoadAssetAtPath<TextAsset>(packagePath + "/package.json") == null)
            {
                Fail($"'{packageName}' did not resolve into the project (no {packagePath}/package.json).");
                return;
            }

            if (EditorUtility.scriptCompilationFailed)
            {
                Fail($"the project has compiler errors after installing '{packageName}'.");
                return;
            }

            var assemblies = CompilationPipeline
                .GetAssemblies(AssembliesType.Editor)
                .Where(assembly => assembly.sourceFiles.Any(
                    file => file.StartsWith(packagePath + "/", StringComparison.Ordinal)))
                .ToArray();

            if (assemblies.Length == 0)
            {
                // A package that only ships precompiled plugins (TestCore and its
                // NSubstitute DLLs) has nothing to compile: that is fine as long
                // as it really carries no C# sources.
                if (!HasCSharpSources(packagePath))
                {
                    Debug.Log($"[upm-ci] '{packageName}' has no C# sources; nothing to compile.");
                    EditorApplication.Exit(0);
                    return;
                }
                Fail($"'{packageName}' resolved but produced no assemblies; are its .asmdef files shipped?");
                return;
            }

            foreach (var assembly in assemblies)
                Debug.Log($"[upm-ci] compiled {assembly.name} ({assembly.sourceFiles.Length} source files)");

            Debug.Log($"[upm-ci] '{packageName}' compiles in a clean project ({assemblies.Length} assemblies).");
            EditorApplication.Exit(0);
        }

        static bool HasCSharpSources(string packagePath)
        {
            var package = UnityEditor.PackageManager.PackageInfo.FindForAssetPath(packagePath + "/package.json");
            var root = package != null ? package.resolvedPath : Path.GetFullPath(packagePath);
            return Directory.Exists(root)
                && Directory.EnumerateFiles(root, "*.cs", SearchOption.AllDirectories).Any();
        }

        static void Fail(string message)
        {
            Debug.LogError("[upm-ci] compile check failed: " + message);
            EditorApplication.Exit(1);
        }
    }
}
