import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../auth/providers/auth_provider.dart';
import '../../camera_proof/widgets/quick_proof_helper.dart';

enum _AccountMenuAction {
  streakChats,
  profile,
  friends,
  theme,
  issueReport,
  logout,
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (!confirmed || !context.mounted) return;

    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
  }

  //reusable helper para sa malalaking action cards sa home screen para maximize yung screen space
  Widget buildHomeActionCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color cardTintColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    var screenHeight = MediaQuery.sizeOf(context).height;
    var screenWidth = MediaQuery.sizeOf(context).width;

    return Expanded(
      child: Card(
        elevation: 2,
        color: cardTintColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: screenWidth*0.05,
              vertical: screenHeight*0.015,
            ),
            child: Row(
              children: [
                //malaking icon container para mas kita at madali i-tap
                Container(
                  padding: EdgeInsets.all(screenWidth*0.035),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor,
                    size: screenHeight*0.04,
                  ),
                ),
                SizedBox(width: screenWidth*0.04),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: screenHeight*0.005),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: screenHeight*0.035,
                  color: Colors.grey.shade600,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    var greetingName = 'Buddy';
    if (user != null && user.firstName.isNotEmpty){
      greetingName = user.firstName;
    }

    var screenWidth = MediaQuery.sizeOf(context).width;
    var screenHeight = MediaQuery.sizeOf(context).height;

    return Scaffold(
      appBar: AppBar(
        title: const Text('BuddySystem'),
        actions: [
          IconButton(
            icon: const Icon(Icons.local_fire_department_outlined),
            tooltip: 'Streak Chats',
            onPressed: () {
              Navigator.of(context).pushNamed(AppRoutes.streakChats);
            },
          ),
          PopupMenuButton<_AccountMenuAction>(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Account menu',
            onSelected: (action) {
              switch (action) {
                case _AccountMenuAction.streakChats:
                  Navigator.of(context).pushNamed(AppRoutes.streakChats);
                  break;
                case _AccountMenuAction.profile:
                  Navigator.of(context).pushNamed(AppRoutes.profile);
                  break;
                case _AccountMenuAction.friends:
                  Navigator.of(context).pushNamed(AppRoutes.friends);
                  break;
                case _AccountMenuAction.theme:
                  Navigator.of(context).pushNamed(AppRoutes.themeSettings);
                  break;
                case _AccountMenuAction.issueReport:
                  Navigator.of(context).pushNamed(AppRoutes.issueReport);
                  break;
                case _AccountMenuAction.logout:
                  _handleLogout(context);
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _AccountMenuAction.streakChats,
                child: ListTile(
                  leading: Icon(Icons.local_fire_department_outlined),
                  title: Text('Streak Chats'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.profile,
                child: ListTile(
                  leading: Icon(Icons.person_outline_rounded),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.friends,
                child: ListTile(
                  leading: Icon(Icons.people_outline_rounded),
                  title: Text('Friends'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.theme,
                child: ListTile(
                  leading: Icon(Icons.brightness_6_outlined),
                  title: Text('Theme Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.issueReport,
                child: ListTile(
                  leading: Icon(Icons.bug_report_outlined),
                  title: Text('Report an Issue'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: _AccountMenuAction.logout,
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Logout'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(screenWidth*0.05),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Welcome back, $greetingName!',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: screenHeight*0.005),
              Text(
                'Stay consistent with your daily habits and accountability buddies.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              ),
              SizedBox(height: screenHeight*0.02),
              //expanded cards para sakupin yung vertical space ng home screen
              buildHomeActionCard(
                context: context,
                icon: Icons.local_fire_department,
                iconColor: Colors.deepOrange,
                cardTintColor: Colors.orange.shade50,
                title: 'Streak Chats',
                subtitle: 'Submit daily task proofs and keep your streaks alive',
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.streakChats);
                },
              ),
              SizedBox(height: screenHeight*0.015),
              //quick proof button before accountability buddies para di na need pumasok sa specific chat
              buildHomeActionCard(
                context: context,
                icon: Icons.add_a_photo_outlined,
                iconColor: Colors.deepOrange,
                cardTintColor: Colors.white,
                title: 'Submit Quick Proof',
                subtitle: 'Send today\'s proof to one or all buddies',
                onTap: () {
                  QuickProofHelper.startQuickProofFlow(context);
                },
              ),
              SizedBox(height: screenHeight*0.015),
              buildHomeActionCard(
                context: context,
                icon: Icons.people_outline_rounded,
                iconColor: Colors.blue.shade700,
                cardTintColor: Colors.white,
                title: 'Accountability Buddies',
                subtitle: 'Manage friends and buddy requests',
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.friends);
                },
              ),
              SizedBox(height: screenHeight*0.015),
              buildHomeActionCard(
                context: context,
                icon: Icons.bug_report_outlined,
                iconColor: Colors.grey.shade800,
                cardTintColor: Colors.white,
                title: 'Report an Issue',
                subtitle: 'Submit bug reports or app feedback',
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.issueReport);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}