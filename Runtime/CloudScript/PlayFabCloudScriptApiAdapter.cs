using System;
using PlayFab.ClientModels;

namespace PlayFab.CloudScript
{
    public sealed class PlayFabCloudScriptApiAdapter : ICloudScriptApi
    {
        /// Un fallo dentro del script llega como resultado con error, no como error de la llamada.
        public void Execute(string functionName, object arguments, Action<string> onSuccess, Action<string> onError)
        {
            var request = new ExecuteCloudScriptRequest { FunctionName = functionName, FunctionParameter = arguments };

            PlayFabClientAPI.ExecuteCloudScript(request, result =>
            {
                if (result.Error != null)
                    onError(result.Error.Error + ": " + result.Error.Message);
                else
                    onSuccess(PluginManager.GetPlugin<ISerializerPlugin>(PluginContract.PlayFab_Serializer).SerializeObject(result.FunctionResult));
            }, error => onError(error.ErrorMessage));
        }
    }
}
