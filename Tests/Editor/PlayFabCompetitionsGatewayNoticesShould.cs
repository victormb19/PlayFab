using System;
using System.Collections.Generic;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.Competitions;
using PlayFab.DataModels;
using PlayFab.GroupsModels;
using PlayFab.ProfilesModels;
using GroupKey = PlayFab.GroupsModels.EntityKey;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabCompetitionsGatewayNoticesShould
    {
        private IPlayFabGroupsApi groups;
        private IPlayFabDataApi data;
        private IPlayFabEntityProfilesApi profiles;
        private PlayFabCompetitionsGateway playFabCompetitionsGateway;

        [SetUp]
        public void SetUp()
        {
            groups = Substitute.For<IPlayFabGroupsApi>();
            data = Substitute.For<IPlayFabDataApi>();
            profiles = Substitute.For<IPlayFabEntityProfilesApi>();
            playFabCompetitionsGateway = new PlayFabCompetitionsGateway(groups, data, profiles, Substitute.For<IPlayFabEntity>(), Substitute.For<PlayFab.CloudScript.ICloudScriptApi>(), Substitute.For<PlayFab.Profile.IPlayFabProfileApi>());
        }

        [Test]
        public void Describe_An_Invitation_With_The_Competition_And_The_Inviter()
        {
            InvitedTo("g1", "{\"name\":\"Liga\",\"kind\":\"PlayerMade\",\"creatorId\":\"p2\"}");
            profiles.GetProfile(Arg.Any<GetEntityProfileRequest>(),
                Arg.Invoke(new GetEntityProfileResponse { Profile = new EntityProfileBody { DisplayName = "Speedy" } }),
                Arg.Any<Action<PlayFabError>>());

            var invitation = LoadInvitations().Value[0];

            Assert.That((invitation.CompetitionId, invitation.CompetitionName, invitation.InviterName),
                Is.EqualTo(("g1", "Liga", "Speedy")));
        }

        [Test]
        public void Leave_Out_Invitations_To_Groups_That_Are_Not_Competitions()
        {
            InvitedTo("g1", null);

            var invitations = LoadInvitations();

            Assert.That(invitations.Value, Is.Empty);
        }

        private void InvitedTo(string groupId, string json)
        {
            var invitation = new GroupInvitation
            {
                Group = new GroupKey { Id = groupId, Type = "group" },
                InvitedByEntity = new EntityWithLineage { Key = new GroupKey { Id = "p2", Type = "title_player_account" } }
            };
            groups.ListMembershipOpportunities(Arg.Any<ListMembershipOpportunitiesRequest>(),
                Arg.Invoke(new ListMembershipOpportunitiesResponse { Invitations = new List<GroupInvitation> { invitation } }),
                Arg.Any<Action<PlayFabError>>());
            var objects = new Dictionary<string, ObjectResult>();
            if (json != null)
                objects["competition"] = new ObjectResult { EscapedDataObject = json };
            data.GetObjects(Arg.Any<GetObjectsRequest>(), Arg.Invoke(new GetObjectsResponse { Objects = objects }),
                Arg.Any<Action<PlayFabError>>());
        }

        private OperationResult<IReadOnlyList<CompetitionInvitation>> LoadInvitations()
        {
            OperationResult<IReadOnlyList<CompetitionInvitation>> loaded = null;
            playFabCompetitionsGateway.LoadInvitations(result => loaded = result);
            return loaded;
        }
    }
}
