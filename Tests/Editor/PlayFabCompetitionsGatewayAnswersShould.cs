using System;
using NSubstitute;
using NUnit.Framework;
using PlayFab.Competitions;
using PlayFab.GroupsModels;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabCompetitionsGatewayAnswersShould
    {
        private IPlayFabGroupsApi groups;
        private IPlayFabEntity entity;
        private PlayFabCompetitionsGateway playFabCompetitionsGateway;

        [SetUp]
        public void SetUp()
        {
            groups = Substitute.For<IPlayFabGroupsApi>();
            entity = Substitute.For<IPlayFabEntity>();
            entity.Current.Returns(new EntityKey { Id = "me", Type = "title_player_account" });
            playFabCompetitionsGateway = new PlayFabCompetitionsGateway(
                groups, Substitute.For<IPlayFabDataApi>(), Substitute.For<IPlayFabEntityProfilesApi>(), entity, Substitute.For<PlayFab.CloudScript.ICloudScriptApi>(), Substitute.For<PlayFab.Profile.IPlayFabProfileApi>());
        }

        [Test]
        public void Accept_The_Invitation_To_The_Group()
        {
            playFabCompetitionsGateway.AnswerInvitation("g1", true, _ => { });

            groups.Received().AcceptGroupInvitation(Arg.Is<AcceptGroupInvitationRequest>(request => request.Group.Id == "g1"),
                Arg.Any<Action<EmptyResponse>>(), Arg.Any<Action<PlayFabError>>());
        }

        [Test]
        public void Remove_The_Players_Invitation_When_It_Is_Rejected()
        {
            playFabCompetitionsGateway.AnswerInvitation("g1", false, _ => { });

            groups.Received().RemoveGroupInvitation(
                Arg.Is<RemoveGroupInvitationRequest>(request => request.Group.Id == "g1" && request.Entity.Id == "me"),
                Arg.Any<Action<EmptyResponse>>(), Arg.Any<Action<PlayFabError>>());
        }
    }
}
