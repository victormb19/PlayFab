using System.Collections.Generic;

namespace PlayFab.CloudScript
{
    /// Los parámetros de una función del CloudScript, como diccionario que el serializador de PlayFab entiende.
    public static class Arguments
    {
        public static Dictionary<string, object> Of(params object[] pairs)
        {
            var arguments = new Dictionary<string, object>();
            for (var index = 0; index + 1 < pairs.Length; index += 2)
                arguments[(string)pairs[index]] = pairs[index + 1];
            return arguments;
        }
    }
}
