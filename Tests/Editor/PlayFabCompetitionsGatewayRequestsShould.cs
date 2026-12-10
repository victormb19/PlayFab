using System;
using System.Collections.Generic;
using GameBackEnd;
using GameBackEnd.Players.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.Competitions;
using PlayFab.GroupsModels;
using PlayFab.ProfilesModels;
using GroupKey = PlayFab.GroupsModels.EntityKey;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabCompetitionsGatewayRequestsShould
    {
        private IPlayFabGroupsApi groups;
        private PlayFabCompetitionsGateway playFabCompetitionsGateway;

        [SetUp]
        public void SetUp()
        {
            groups = Substitute.For<IPlayFabGroupsApi>();
            var profiles = Substitute.For<IPlayFabEntityProfilesApi>();
            profiles.GetProfile(Arg.Any<GetEntityProfileRequest>(),
                Arg.Invoke(new GetEntityProfileResponse { Profile = new EntityProfileBody { DisplayName = "Maxi Turbo" } }),
                Arg.Any<Action<PlayFabError>>());
            playFabCompetitionsGateway = new PlayFabCompetitionsGateway(
                groups, Substitute.For<IPlayFabDataApi>(), profiles, Substitute.For<IPlayFabEntity>(), Substitute.For<PlayFab.CloudScript.ICloudScriptApi>(), Substitute.For<PlayFab.Profile.IPlayFabProfileApi>());
            var applicant = new EntityWithLineage
            {
                Key = new GroupKey { Id = "t2", Type = "title_player_account" },
                Lineage = new Dictionary<string, GroupKey> { { "master_player_account", new GroupKey { Id = "p2", Type = "master_player_account" } } }
            };
            groups.ListGroupApplications(Arg.Any<ListGroupApplicationsRequest>(),
                Arg.Invoke(new ListGroupApplicationsResponse { Applications = new List<GroupApplication> { new GroupApplication { Entity = applicant } } }),
                Arg.Any<Action<PlayFabError>>());
        }

        [Test]
        public void Name_Each_Applicant_By_Their_Player_Id_And_Pilot_Name()
        {
            OperationResult<IReadOnlyList<PlayerRef>> listed = null;

            playFabCompetitionsGateway.ListJoinRequests("g1", result => listed = result);

            Assert.That((listed.Value[0].PlayerId, listed.Value[0].PilotName), Is.EqualTo(("p2", "Maxi Turbo")));
        }

        [Test]
        public void Accept_An_Applicant_With_Their_Title_Entity()
        {
            playFabCompetitionsGateway.ListJoinRequests("g1", _ => { });

            playFabCompetitionsGateway.AnswerJoinRequest("g1", "p2", true, _ => { });

            groups.Received().AcceptGroupApplication(Arg.Is<AcceptGroupApplicationRequest>(request => request.Entity.Id == "t2"),
                Arg.Any<Action<EmptyResponse>>(), Arg.Any<Action<PlayFabError>>());
        }
    }
}
