using System;
using PlayFab.ProfilesModels;

namespace PlayFab.Competitions
{
    /// El perfil de otra entidad: de ahí sale el nombre de quien invita.
    public interface IPlayFabEntityProfilesApi
    {
        void GetProfile(GetEntityProfileRequest request, Action<GetEntityProfileResponse> onSuccess, Action<PlayFabError> onError);
    }
}
