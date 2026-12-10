using System;
using GameBackEnd;
using GameBackEnd.Players.Domain;
using NSubstitute;
using NUnit.Framework;
using PlayFab.ClientModels;
using PlayFab.Players;
using PlayFab.Profile;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabPlayerDirectoryShould
    {
        private IPlayFabProfileApi profile;
        private PlayFabPlayerDirectory playFabPlayerDirectory;

        [SetUp]
        public void SetUp()
        {
            profile = Substitute.For<IPlayFabProfileApi>();
            playFabPlayerDirectory = new PlayFabPlayerDirectory(profile);
        }

        [Test]
        public void Find_The_Player_By_Their_Title_Display_Name()
        {
            profile.GetAccountInfo(Arg.Is<GetAccountInfoRequest>(request => request.TitleDisplayName == "Maxi"),
                Arg.Invoke(new GetAccountInfoResult { AccountInfo = new UserAccountInfo { PlayFabId = "p2" } }), Arg.Any<Action<PlayFabError>>());

            Assert.That(Find("Maxi").Value.PlayerId, Is.EqualTo("p2"));
        }

        [Test]
        public void Give_No_Player_When_The_Name_Does_Not_Exist()
        {
            profile.GetAccountInfo(Arg.Any<GetAccountInfoRequest>(), Arg.Any<Action<GetAccountInfoResult>>(),
                Arg.Invoke(new PlayFabError { Error = PlayFabErrorCode.AccountNotFound }));

            var found = Find("Nadie");

            Assert.That((found.Success, found.Value), Is.EqualTo((true, (PlayerRef)null)));
        }

        private OperationResult<PlayerRef> Find(string name)
        {
            OperationResult<PlayerRef> found = null;
            playFabPlayerDirectory.FindByPilotName(name, result => found = result);
            return found;
        }
    }
}
