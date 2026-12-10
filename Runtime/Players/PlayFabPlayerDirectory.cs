using System;
using GameBackEnd;
using GameBackEnd.Players.Domain;
using GameBackEnd.Players.Ports.Out;
using PlayFab.ClientModels;
using PlayFab.Profile;

namespace PlayFab.Players
{
    /// El nombre de piloto es el nombre visible de la cuenta en el título.
    public sealed class PlayFabPlayerDirectory : IPlayerDirectory
    {

        private readonly IPlayFabProfileApi profile;

        public PlayFabPlayerDirectory(IPlayFabProfileApi profile)
        {
            this.profile = profile;
        }

        public void FindByPilotName(string pilotName, Action<OperationResult<PlayerRef>> onDone)
        {
            profile.GetAccountInfo(new GetAccountInfoRequest { TitleDisplayName = pilotName },
                result => onDone(OperationResult<PlayerRef>.Succeeded(new PlayerRef(result.AccountInfo.PlayFabId, pilotName))),
                error => onDone(error.Error == PlayFabErrorCode.AccountNotFound
                    ? OperationResult<PlayerRef>.Succeeded(null)
                    : OperationResult<PlayerRef>.Failed(error.ErrorMessage)));
        }
    }
}
