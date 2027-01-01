<div align="center">

# 💠 dotfiles [^1]  

### A better way to manage your dotfiles *(or any other non directory-specific files [^2])*.

You will never have to put all your dotfiles into one folder or use symlinks ever again.

*(The instructions below are written for **Manjaro Linux** with **bash**, **Git** and **OpenSSH** installed, and a GitHub SSH key.)*

</div>

***

### Set up a new machine:
1. `git clone --bare -c status.showUntrackedFiles=no -c branch.main.remote=origin -c branch.main.merge=refs/heads/main https://github.com/zahradnik-ondrej/dotfiles.git $HOME/.dotfiles`
2. `git --git-dir=$HOME/.dotfiles --work-tree=$HOME checkout -f`
3. `git --git-dir=$HOME/.dotfiles remote set-url origin git@github.com:zahradnik-ondrej/dotfiles.git`
4. `update-desktop-database $HOME/.local/share/applications`

***

### Add / update a dotfile:
1. `dots add <file/directory_name>`  
2. `dots commit -m "Add/Update <file/directory_name(s)>"`  
3. `dots push`

### Update all dotfiles:
1. `dots add -u`
2. `dots commit -m "Update all files"`  
3. `dots push`

### Stop tracking a dotfile:
1. `dots rm --cached <file_name>` or `dots rm -r --cached <directory_name>`
2. `dots commit -m "Remove <file/directory_name(s)>"`  
3. `dots push`

### Update the local repository:
* `dots pull`

***

### Create a new dotfiles repository:
1. `git init --bare $HOME/.dotfiles`  
2. `echo "alias dots='/usr/bin/git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME'" >> $HOME/.bashrc`  
3. `exec bash`  
4. `dots config status.showUntrackedFiles no`  
5. create a new repository on GitHub *(or any other Git server hosting service)* but do **NOT** include a `README.md` or any other files such as a license  
6. `dots remote add origin git@github.com:<username>/<repository_name>.git`  
7. `dots config branch.main.remote origin && dots config branch.main.merge refs/heads/main`

[^1]: Inspired by a YouTube video from [DistroTube](https://www.youtube.com/@DistroTube) - [Git Bare Repository - A Better Way To Manage Dotfiles](https://www.youtube.com/watch?v=tBoLDpTWVOM&ab_channel=DistroTube) and a blog post by [Nicola Paolucci](https://twitter.com/durdn) - [Dotfiles: Best Way to Store in a Bare Git Repository](https://www.atlassian.com/git/tutorials/dotfiles).

[^2]: While this approach mainly serves as a better way to manage dotfiles, there is nothing special about it so that it couldn't be used for other types of files. That means you could use this approach for backing up any kind of data such as documents *(Word, PDF, etc.)*, media files *(pictures, videos, music)* or software, especially if you are hosting your own Git server or paying for one *(that's mainly due to storage, security and privacy concerns when it comes to backing up your data this way)*.
