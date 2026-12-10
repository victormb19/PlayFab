using NUnit.Framework;
using PlayFab.Auth;
using PlayFab.Profile;

namespace PlayFab.Tests
{
    [TestFixture]
    public class PlayFabBackendInstallerShould
    {
        private PlayFabBackendInstaller installer;

        [SetUp]
        public void SetUp()
        {
            installer = new PlayFabBackendInstaller();
        }

        [Test]
        public void Create_Auth_Service_Not_Null()
        {
            var authService = installer.CreateAuthService();

            Assert.That(authService, Is.Not.Null);
        }

        [Test]
        public void Create_Auth_Service_Of_Correct_Type()
        {
            var authService = installer.CreateAuthService();

            Assert.That(authService, Is.TypeOf<PlayFabAuthService>());
        }

        [Test]
        public void Create_The_Friends_Service_Of_GameBackEnd()
        {
            var friendsService = installer.CreateFriendsService();

            Assert.That(friendsService, Is.TypeOf<GameBackEnd.Friends.Application.FriendsService>());
        }

        [Test]
        public void Create_Profile_Service_Of_Correct_Type()
        {
            var profileService = installer.CreateProfileService();

            Assert.That(profileService, Is.TypeOf<PlayFabProfileService>());
        }
    }
}
