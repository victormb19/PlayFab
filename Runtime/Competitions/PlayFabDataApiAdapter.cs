using System;
using PlayFab.DataModels;

namespace PlayFab.Competitions
{
    public sealed class PlayFabDataApiAdapter : IPlayFabDataApi
    {
        public void GetObjects(GetObjectsRequest request, Action<GetObjectsResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabDataAPI.GetObjects(request, onSuccess, onError);
        }

        public void SetObjects(SetObjectsRequest request, Action<SetObjectsResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabDataAPI.SetObjects(request, onSuccess, onError);
        }
    }
}
