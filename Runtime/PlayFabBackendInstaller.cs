using GameBackEnd;
using GameBackEnd.Auth;
using GameBackEnd.Competitions.Ports.Out;
using GameBackEnd.Friends.Ports.Out;
using GameBackEnd.Players.Ports.Out;
using GameBackEnd.Profile;
using PlayFab.Auth;
using PlayFab.CloudScript;
using PlayFab.Competitions;
using PlayFab.Friends;
using PlayFab.Players;
using PlayFab.Profile;

namespace PlayFab
{
    public class PlayFabBackendInstaller : BackendInstaller
    {
        public override IAuthService CreateAuthService()
        {
            var api = new PlayFabClientApiAdapter();
            return new PlayFabAuthService(api);
        }

        public override IProfileService CreateProfileService()
        {
            var api = new PlayFabProfileApiAdapter();
            return new PlayFabProfileService(api);
        }

        protected override IFriendsGateway CreateFriendsGateway()
        {
            return new PlayFabFriendsGateway(new PlayFabFriendsApiAdapter(), new PlayFabCloudScriptApiAdapter());
        }

        protected override IPlayerDirectory CreatePlayerDirectory()
        {
            return new PlayFabPlayerDirectory(new PlayFabProfileApiAdapter());
        }

        protected override ICompetitionsGateway CreateCompetitionsGateway()
        {
            return new PlayFabCompetitionsGateway(
                new PlayFabGroupsApiAdapter(), new PlayFabDataApiAdapter(), new PlayFabEntityProfilesApiAdapter(),
                new PlayFabSessionEntity(), new PlayFabCloudScriptApiAdapter(), new PlayFabProfileApiAdapter());
        }
    }
}
