using System;

namespace PlayFab.CloudScript
{
    /// Llama a una función del CloudScript del título y devuelve su resultado como JSON.
    public interface ICloudScriptApi
    {
        void Execute(string functionName, object arguments, Action<string> onSuccess, Action<string> onError);
    }
}
