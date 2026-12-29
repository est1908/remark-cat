on sendAgentMail(fromAddress, toAddress, subjectText, messageText, pdfPath)
    set pdfFile to (POSIX file pdfPath) as alias
    tell application id "com.apple.mail"
        set matchingAccount to false
        repeat with mailAccount in (every account whose enabled is true)
            if (email addresses of mailAccount) contains fromAddress then
                set matchingAccount to true
                exit repeat
            end if
        end repeat
        if not matchingAccount then error "The From address is not configured in an enabled Mail account." number 2401

        set emailMessage to make new outgoing message with properties {subject:subjectText, content:messageText & return & return, visible:false, sender:fromAddress}
        tell emailMessage
            make new to recipient at end of to recipients with properties {address:toAddress}
            tell content to make new attachment with properties {file name:pdfFile} at after the last paragraph
        end tell
        return send emailMessage
    end tell
end sendAgentMail
