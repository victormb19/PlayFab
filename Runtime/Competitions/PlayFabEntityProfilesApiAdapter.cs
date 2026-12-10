using System;
using PlayFab.ProfilesModels;

namespace PlayFab.Competitions
{
    public sealed class PlayFabEntityProfilesApiAdapter : IPlayFabEntityProfilesApi
    {
        public void GetProfile(GetEntityProfileRequest request, Action<GetEntityProfileResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabProfilesAPI.GetProfile(request, onSuccess, onError);
        }
    }
}
