using System;
using PlayFab.DataModels;

namespace PlayFab.Competitions
{
    /// Los objetos de entidad donde cada grupo guarda los datos de su competición.
    public interface IPlayFabDataApi
    {
        void GetObjects(GetObjectsRequest request, Action<GetObjectsResponse> onSuccess, Action<PlayFabError> onError);
        void SetObjects(SetObjectsRequest request, Action<SetObjectsResponse> onSuccess, Action<PlayFabError> onError);
    }
}
