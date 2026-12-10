using System;
using System.Collections.Generic;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.CloudScript;
using PlayFab.Competitions;
using PlayFab.GroupsModels;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabCompetitionsGatewaySearchShould
    {
        private IPlayFabGroupsApi groups;
        private ICloudScriptApi cloud;
        private PlayFabCompetitionsGateway playFabCompetitionsGateway;

        [SetUp]
        public void SetUp()
        {
            groups = Substitute.For<IPlayFabGroupsApi>();
            cloud = Substitute.For<ICloudScriptApi>();
            playFabCompetitionsGateway = new PlayFabCompetitionsGateway(groups, Substitute.For<IPlayFabDataApi>(),
                Substitute.For<IPlayFabEntityProfilesApi>(), Substitute.For<IPlayFabEntity>(), cloud, Substitute.For<PlayFab.Profile.IPlayFabProfileApi>());
        }

        [Test]
        public void Read_The_Competitions_The_Server_Finds()
        {
            const string json = "{\"competitions\":[{\"id\":\"g1\",\"name\":\"Liga del Garaje\",\"kind\":\"PlayerMade\"," +
                                "\"creatorId\":\"p2\",\"creatorName\":\"Speedy\",\"members\":8}]}";
            cloud.Execute("searchCompetitions", Arg.Any<object>(), Arg.Invoke(json), Arg.Any<Action<string>>());
            OperationResult<IReadOnlyList<CompetitionData>> found = null;

            playFabCompetitionsGateway.Search("liga", result => found = result);

            var competition = found.Value[0];
            Assert.That((competition.Name, competition.CreatorName, competition.MemberCount), Is.EqualTo(("Liga del Garaje", "Speedy", 8)));
        }

        [Test]
        public void Ask_The_Server_For_The_Competitions_Of_A_Friend()
        {
            playFabCompetitionsGateway.ListFriendCompetitions("p2", _ => { });

            cloud.Received().Execute("getFriendCompetitions", Arg.Any<object>(), Arg.Any<Action<string>>(), Arg.Any<Action<string>>());
        }

        [Test]
        public void Apply_To_The_Group_To_Ask_To_Join()
        {
            playFabCompetitionsGateway.RequestToJoin("g1", _ => { });

            groups.Received().ApplyToGroup(Arg.Is<ApplyToGroupRequest>(request => request.Group.Id == "g1"),
                Arg.Any<Action<ApplyToGroupResponse>>(), Arg.Any<Action<PlayFabError>>());
        }
    }
}
