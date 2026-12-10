using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.Competitions;
using PlayFab.DataModels;
using PlayFab.GroupsModels;
using GroupKey = PlayFab.GroupsModels.EntityKey;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabCompetitionsGatewayShould
    {
        private IPlayFabGroupsApi groups;
        private IPlayFabDataApi data;
        private PlayFabCompetitionsGateway playFabCompetitionsGateway;

        [SetUp]
        public void SetUp()
        {
            groups = Substitute.For<IPlayFabGroupsApi>();
            data = Substitute.For<IPlayFabDataApi>();
            playFabCompetitionsGateway = new PlayFabCompetitionsGateway(groups, data, Substitute.For<IPlayFabEntityProfilesApi>(), Substitute.For<IPlayFabEntity>(), Substitute.For<PlayFab.CloudScript.ICloudScriptApi>(), Substitute.For<PlayFab.Profile.IPlayFabProfileApi>());
        }

        [Test]
        public void List_The_Groups_Of_The_Player_With_Their_Competition_Name()
        {
            MemberOf("g1", "g2");
            Described("g1", "{\"name\":\"Liga\",\"kind\":\"PlayerMade\",\"creatorId\":\"me\"}");
            Described("g2", "{\"name\":\"Copa\",\"kind\":\"PlayerMade\",\"creatorId\":\"other\"}");

            var listed = ListMine();

            Assert.That(listed.Value.Select(one => one.Name), Is.EqualTo(new[] { "Liga", "Copa" }));
        }

        [Test]
        public void Leave_Out_Groups_That_Are_Not_Competitions()
        {
            MemberOf("g1");
            data.GetObjects(Arg.Any<GetObjectsRequest>(),
                Arg.Invoke(new GetObjectsResponse { Objects = new Dictionary<string, ObjectResult>() }), Arg.Any<Action<PlayFabError>>());

            var listed = ListMine();

            Assert.That(listed.Value, Is.Empty);
        }

        [Test]
        public void Fail_The_List_When_Groups_Cannot_Be_Read()
        {
            groups.ListMembership(Arg.Any<ListMembershipRequest>(), Arg.Any<Action<ListMembershipResponse>>(),
                Arg.Invoke(new PlayFabError { ErrorMessage = "offline" }));

            var listed = ListMine();

            Assert.That(listed.Success, Is.False);
        }

        [Test]
        public void Save_The_Name_And_Creator_On_The_New_Group()
        {
            groups.CreateGroup(Arg.Any<CreateGroupRequest>(),
                Arg.Invoke(new CreateGroupResponse { Group = new GroupKey { Id = "g1", Type = "group" } }), Arg.Any<Action<PlayFabError>>());

            playFabCompetitionsGateway.Create("Liga", "me", _ => { });

            data.Received().SetObjects(Arg.Is<SetObjectsRequest>(request => request.Entity.Id == "g1"
                    && request.Objects[0].EscapedDataObject.Contains("\"name\":\"Liga\"")
                    && request.Objects[0].EscapedDataObject.Contains("\"creatorId\":\"me\"")),
                Arg.Any<Action<SetObjectsResponse>>(), Arg.Any<Action<PlayFabError>>());
        }

        private void MemberOf(params string[] groupIds)
        {
            var memberships = groupIds.Select(id => new GroupWithRoles { Group = new GroupKey { Id = id, Type = "group" } });
            var response = new ListMembershipResponse { Groups = memberships.ToList() };
            groups.ListMembership(Arg.Any<ListMembershipRequest>(), Arg.Invoke(response), Arg.Any<Action<PlayFabError>>());
        }

        private void Described(string groupId, string json)
        {
            var objects = new Dictionary<string, ObjectResult> { { "competition", new ObjectResult { EscapedDataObject = json } } };
            data.GetObjects(Arg.Is<GetObjectsRequest>(request => request.Entity.Id == groupId),
                Arg.Invoke(new GetObjectsResponse { Objects = objects }), Arg.Any<Action<PlayFabError>>());
        }

        private OperationResult<IReadOnlyList<CompetitionData>> ListMine()
        {
            OperationResult<IReadOnlyList<CompetitionData>> listed = null;
            playFabCompetitionsGateway.ListMine(result => listed = result);
            return listed;
        }
    }
}
