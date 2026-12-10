using System;
using GameBackEnd;
using UnityEngine;

namespace PlayFab.CloudScript
{
    /// Envuelve una llamada al CloudScript en un OperationResult, leyendo la respuesta con JsonUtility.
    public static class CloudCall
    {
        public static void Run(ICloudScriptApi api, string functionName, object arguments, Action<OperationResult> onDone)
        {
            api.Execute(functionName, arguments, _ => onDone(OperationResult.Succeeded()), error => onDone(OperationResult.Failed(error)));
        }

        public static void Run<TResponse, TResult>(ICloudScriptApi api, string functionName, object arguments,
            Func<TResponse, TResult> read, Action<OperationResult<TResult>> onDone)
        {
            api.Execute(functionName, arguments,
                json => onDone(OperationResult<TResult>.Succeeded(read(JsonUtility.FromJson<TResponse>(json)))),
                error => onDone(OperationResult<TResult>.Failed(error)));
        }
    }
}
