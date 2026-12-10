using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Friends.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.ClientModels;
using PlayFab.CloudScript;
using PlayFab.Friends;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabFriendsGatewayShould
    {
        private IPlayFabFriendsApi friends;
        private ICloudScriptApi cloud;
        private PlayFabFriendsGateway playFabFriendsGateway;

        [SetUp]
        public void SetUp()
        {
            friends = Substitute.For<IPlayFabFriendsApi>();
            cloud = Substitute.For<ICloudScriptApi>();
            playFabFriendsGateway = new PlayFabFriendsGateway(friends, cloud);
        }

        [Test]
        public void Read_The_Status_Of_Each_Friend_From_Its_Tag()
        {
            var list = new List<FriendInfo>
            {
                Friend("p1", "confirmed"), Friend("p2", "requestee"), Friend("p3", "requester"), Friend("p4", null)
            };
            friends.GetFriendsList(Arg.Any<GetFriendsListRequest>(), Arg.Invoke(new GetFriendsListResult { Friends = list }),
                Arg.Any<Action<PlayFabError>>());
            OperationResult<IReadOnlyList<FriendData>> read = null;

            playFabFriendsGateway.List(result => read = result);

            Assert.That(read.Value.Select(one => one.Status), Is.EqualTo(new[]
            {
                FriendStatus.Confirmed, FriendStatus.RequestSent, FriendStatus.RequestReceived, FriendStatus.Confirmed
            }));
        }

        [Test]
        public void Ask_The_Server_To_Send_The_Request()
        {
            playFabFriendsGateway.SendRequest("p2", _ => { });

            cloud.Received().Execute("sendFriendRequest", Arg.Any<object>(), Arg.Any<Action<string>>(), Arg.Any<Action<string>>());
        }

        private static FriendInfo Friend(string id, string tag)
        {
            return new FriendInfo { FriendPlayFabId = id, TitleDisplayName = id, Tags = tag == null ? null : new List<string> { tag } };
        }
    }
}
