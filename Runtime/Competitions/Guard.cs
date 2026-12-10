using System;
using GameBackEnd;

namespace PlayFab.Competitions
{
    /// Sin sesión o sin TitleId el SDK de PlayFab lanza en vez de llamar al error: se convierte en fallo.
    internal static class Guard
    {
        public static void Run<T>(Action<OperationResult<T>> onDone, Action call)
        {
            Run(call, message => onDone(OperationResult<T>.Failed(message)));
        }

        public static void Run(Action<OperationResult> onDone, Action call)
        {
            Run(call, message => onDone(OperationResult.Failed(message)));
        }

        private static void Run(Action call, Action<string> onFailure)
        {
            try
            {
                call();
            }
            catch (Exception exception)
            {
                onFailure(exception.Message);
            }
        }
    }
}
